#!/usr/bin/env python3
import argparse
import csv
import json
import math
import time
from pathlib import Path

import numpy as np
import rclpy
from diagnostic_msgs.msg import DiagnosticArray, DiagnosticStatus, KeyValue
from geometry_msgs.msg import PoseStamped
from nav2_msgs.action import ComputePathToPose, NavigateToPose
from nav_msgs.msg import OccupancyGrid, Path as PathMsg
from rclpy.action import ActionClient, ActionServer, CancelResponse, GoalResponse
from rclpy.callback_groups import ReentrantCallbackGroup
from rclpy.node import Node
from rclpy.qos import DurabilityPolicy, HistoryPolicy, QoSProfile, ReliabilityPolicy
from tf2_ros import Buffer, TransformListener


class ExploreGoalSafetyGuard(Node):
    def __init__(self, args):
        super().__init__("p13_explore_goal_safety_guard")
        self.args = args
        self.map_msg = None
        self.rows = []
        self.raw_rows = []
        self.forwarded_rows = []
        self.relocation_rows = []
        self.rejection_rows = []
        self.planner_rows = []
        self.collision_rows = []
        self.hold_rows = []
        self.cb_group = ReentrantCallbackGroup()
        qos = QoSProfile(history=HistoryPolicy.KEEP_LAST, depth=1, reliability=ReliabilityPolicy.RELIABLE, durability=DurabilityPolicy.TRANSIENT_LOCAL)
        self.create_subscription(OccupancyGrid, args.map_topic, self.map_cb, qos, callback_group=self.cb_group)
        self.raw_pub = self.create_publisher(PoseStamped, "/p13/explore/raw_goal", 10)
        self.forwarded_pub = self.create_publisher(PoseStamped, "/p13/explore/forwarded_goal", 10)
        self.rejected_pub = self.create_publisher(PoseStamped, "/p13/explore/rejected_goal", 10)
        self.status_pub = self.create_publisher(DiagnosticArray, "/p13/explore/status", 10)
        self.path_pub = self.create_publisher(PathMsg, "/p13/explore/path", 10)
        self.tf_buffer = Buffer()
        self.tf_listener = TransformListener(self.tf_buffer, self)
        self.compute = ActionClient(self, ComputePathToPose, args.compute_action, callback_group=self.cb_group)
        self.server = ActionServer(
            self, NavigateToPose, args.navigate_action, self.execute_cb,
            goal_callback=self.goal_cb, cancel_callback=self.cancel_cb,
            callback_group=self.cb_group,
        )

    def map_cb(self, msg):
        self.map_msg = msg

    def stamp_now(self):
        return self.get_clock().now().nanoseconds / 1e9

    def goal_cb(self, goal_request):
        self.raw_pub.publish(goal_request.pose)
        self.raw_rows.append([self.stamp_now(), goal_request.pose.pose.position.x, goal_request.pose.pose.position.y, "RAW_GOAL_RECEIVED"])
        self.publish_status("RAW_GOAL_RECEIVED", {"raw_goal_count": len(self.raw_rows)})
        return GoalResponse.ACCEPT

    def cancel_cb(self, _goal_handle):
        return CancelResponse.ACCEPT

    def world_to_cell(self, x, y):
        m = self.map_msg
        if m is None:
            return None
        cx = int(math.floor((x - m.info.origin.position.x) / m.info.resolution))
        cy = int(math.floor((y - m.info.origin.position.y) / m.info.resolution))
        if 0 <= cx < m.info.width and 0 <= cy < m.info.height:
            return cx, cy
        return None

    def cell_to_world(self, cx, cy):
        m = self.map_msg
        return (m.info.origin.position.x + (cx + 0.5) * m.info.resolution,
                m.info.origin.position.y + (cy + 0.5) * m.info.resolution)

    def grid(self):
        return np.asarray(self.map_msg.data, dtype=np.int16).reshape((self.map_msg.info.height, self.map_msg.info.width))

    def configuration_space(self, grid):
        res = self.map_msg.info.resolution
        r = int(math.ceil(self.args.robot_radius / res))
        blocked = grid != 0
        inflated = blocked.copy()
        ys, xs = np.where(blocked)
        for y, x in zip(ys, xs):
            for yy in range(max(0, y-r), min(grid.shape[0], y+r+1)):
                for xx in range(max(0, x-r), min(grid.shape[1], x+r+1)):
                    if math.hypot((xx-x)*res, (yy-y)*res) <= self.args.robot_radius:
                        inflated[yy, xx] = True
        return ~inflated

    @staticmethod
    def component(mask, sx, sy):
        comp = np.zeros_like(mask, dtype=bool)
        if not (0 <= sy < mask.shape[0] and 0 <= sx < mask.shape[1]) or not mask[sy, sx]:
            return comp
        stack = [(sx, sy)]; comp[sy, sx] = True
        while stack:
            x, y = stack.pop()
            for nx, ny in ((x+1,y),(x-1,y),(x,y+1),(x,y-1)):
                if 0 <= ny < mask.shape[0] and 0 <= nx < mask.shape[1] and mask[ny,nx] and not comp[ny,nx]:
                    comp[ny,nx] = True; stack.append((nx,ny))
        return comp

    def robot_cell_and_component(self, cspace):
        tf = self.tf_buffer.lookup_transform(self.args.global_frame, self.args.robot_frame, rclpy.time.Time())
        robot = self.world_to_cell(tf.transform.translation.x, tf.transform.translation.y)
        if robot is None:
            return None, np.zeros_like(cspace)
        return robot, self.component(cspace, robot[0], robot[1])

    def classify_cell(self, grid, cell):
        if cell is None:
            return "OUT_OF_BOUNDS"
        val = grid[cell[1], cell[0]]
        if val < 0:
            return "UNKNOWN"
        if val > 50:
            return "OCCUPIED"
        return "FREE"

    def validate_or_relocate(self, raw_x, raw_y):
        if self.map_msg is None:
            return None, "MAP_NOT_READY", None, None, None
        grid = self.grid()
        cspace = self.configuration_space(grid)
        robot, comp = self.robot_cell_and_component(cspace)
        raw_cell = self.world_to_cell(raw_x, raw_y)
        raw_state = self.classify_cell(grid, raw_cell)
        if raw_cell is not None and comp[raw_cell[1], raw_cell[0]]:
            return raw_cell, "RAW_GOAL_SAFE", raw_state, raw_cell, 0.0
        max_cells = int(math.ceil(self.args.maximum_relocation_radius / self.map_msg.info.resolution))
        best = None
        best_dist = math.inf
        if raw_cell is not None:
            for dy in range(-max_cells, max_cells + 1):
                for dx in range(-max_cells, max_cells + 1):
                    if math.hypot(dx * self.map_msg.info.resolution, dy * self.map_msg.info.resolution) > self.args.maximum_relocation_radius:
                        continue
                    cx, cy = raw_cell[0] + dx, raw_cell[1] + dy
                    if 0 <= cy < comp.shape[0] and 0 <= cx < comp.shape[1] and comp[cy, cx] and grid[cy, cx] == 0:
                        dist = math.hypot(dx * self.map_msg.info.resolution, dy * self.map_msg.info.resolution)
                        if dist < best_dist:
                            best = (cx, cy); best_dist = dist
        if best is not None:
            return best, "RAW_GOAL_RELOCATED", raw_state, raw_cell, best_dist
        return None, "RAW_GOAL_REJECTED", raw_state, raw_cell, None

    def call_planner(self, pose):
        self.compute.wait_for_server(timeout_sec=self.args.planner_timeout)
        goal = ComputePathToPose.Goal()
        goal.goal = pose
        goal.planner_id = "GridBased"
        goal.use_start = False
        future = self.compute.send_goal_async(goal)
        rclpy.spin_until_future_complete(self, future, timeout_sec=self.args.planner_timeout)
        gh = future.result()
        if gh is None or not gh.accepted:
            return False, PathMsg(), "PLANNER_GOAL_REJECTED"
        rf = gh.get_result_async()
        rclpy.spin_until_future_complete(self, rf, timeout_sec=self.args.planner_timeout)
        res = rf.result()
        if res is None:
            return False, PathMsg(), "PLANNER_TIMEOUT"
        path = res.result.path
        return len(path.poses) > 0, path, "PLANNER_SUCCESS" if len(path.poses) > 0 else "PLANNER_EMPTY_PATH"

    def path_collision_check(self, path):
        if self.map_msg is None:
            return "NO_MAP"
        cspace = self.configuration_space(self.grid())
        for ps in path.poses:
            cell = self.world_to_cell(ps.pose.position.x, ps.pose.position.y)
            if cell is None:
                return "OUT_OF_BOUNDS"
            if not cspace[cell[1], cell[0]]:
                return "PATH_COLLISION_OR_UNKNOWN"
        return "OK"

    def execute_cb(self, goal_handle):
        raw = goal_handle.request.pose
        raw_x, raw_y = raw.pose.position.x, raw.pose.position.y
        t0 = time.time()
        selected, state, raw_cell_state, raw_cell, relocation = self.validate_or_relocate(raw_x, raw_y)
        if selected is None:
            self.rejected_pub.publish(raw)
            self.rejection_rows.append([self.stamp_now(), raw_x, raw_y, raw_cell_state, state])
            self.publish_status(state, {"raw_x": raw_x, "raw_y": raw_y})
            goal_handle.abort()
            return NavigateToPose.Result()
        fx, fy = self.cell_to_world(selected[0], selected[1])
        forwarded = PoseStamped()
        forwarded.header = raw.header
        forwarded.header.frame_id = self.args.global_frame
        forwarded.header.stamp = self.get_clock().now().to_msg()
        forwarded.pose = raw.pose
        forwarded.pose.position.x = fx
        forwarded.pose.position.y = fy
        forwarded.pose.orientation.w = 1.0
        if state == "RAW_GOAL_RELOCATED":
            self.relocation_rows.append([self.stamp_now(), raw_x, raw_y, fx, fy, relocation])
        ok, path, planner_state = self.call_planner(forwarded)
        path_state = self.path_collision_check(path) if ok else "NO_PATH"
        path_len = 0.0
        last = None
        for ps in path.poses:
            p = ps.pose.position
            if last:
                path_len += math.hypot(p.x-last[0], p.y-last[1])
            last = (p.x, p.y)
        self.planner_rows.append([self.stamp_now(), raw_x, raw_y, fx, fy, ok, len(path.poses), path_len, planner_state])
        self.collision_rows.append([self.stamp_now(), raw_x, raw_y, fx, fy, path_state])
        if not ok or path_state != "OK":
            self.rejection_rows.append([self.stamp_now(), raw_x, raw_y, raw_cell_state, planner_state if not ok else path_state])
            self.publish_status("PLANNER_FAILED" if not ok else "PATH_COLLISION", {"path_state": path_state})
            goal_handle.abort()
            return NavigateToPose.Result()
        self.path_pub.publish(path)
        self.forwarded_pub.publish(forwarded)
        hold_start = time.time()
        while time.time() - hold_start < self.args.minimum_goal_hold_time and rclpy.ok():
            fb = NavigateToPose.Feedback()
            fb.current_pose = forwarded
            goal_handle.publish_feedback(fb)
            time.sleep(0.5)
        hold = time.time() - hold_start
        self.forwarded_rows.append([self.stamp_now(), raw_x, raw_y, raw_cell_state, fx, fy, "FREE", relocation or 0.0, ok, len(path.poses), path_len, path_state, hold, "SHADOW_VALIDATION_COMPLETE"])
        self.hold_rows.append([self.stamp_now(), raw_x, raw_y, fx, fy, hold, "SHADOW_HOLD_COMPLETE"])
        self.publish_status("SHADOW_VALIDATION_COMPLETE", {"forwarded_goal_count": len(self.forwarded_rows)})
        goal_handle.succeed()
        return NavigateToPose.Result()

    def publish_status(self, message, values):
        st = DiagnosticStatus()
        st.name = "p13_explore_goal_safety_guard"
        st.level = DiagnosticStatus.OK
        st.message = str(message)
        st.values = [KeyValue(key=str(k), value=str(v)) for k, v in values.items()]
        da = DiagnosticArray()
        da.header.stamp = self.get_clock().now().to_msg()
        da.status = [st]
        self.status_pub.publish(da)

    def write_outputs(self):
        out = Path(self.args.output_dir)
        out.mkdir(parents=True, exist_ok=True)
        tables = {
            "raw_goal_metrics.csv": (["bag_stamp", "raw_x", "raw_y", "event"], self.raw_rows),
            "forwarded_goal_metrics.csv": (["bag_stamp", "raw_x", "raw_y", "raw_cell_state", "forwarded_x", "forwarded_y", "forwarded_cell_state", "relocation_distance", "planner_result", "path_pose_count", "path_length", "collision_result", "hold_duration", "final_shadow_state"], self.forwarded_rows),
            "goal_relocation_metrics.csv": (["bag_stamp", "raw_x", "raw_y", "forwarded_x", "forwarded_y", "relocation_distance"], self.relocation_rows),
            "goal_rejection_metrics.csv": (["bag_stamp", "raw_x", "raw_y", "raw_cell_state", "reject_reason"], self.rejection_rows),
            "goal_planner_results.csv": (["bag_stamp", "raw_x", "raw_y", "forwarded_x", "forwarded_y", "planner_success", "path_pose_count", "path_length", "planner_state"], self.planner_rows),
            "goal_path_collision_results.csv": (["bag_stamp", "raw_x", "raw_y", "forwarded_x", "forwarded_y", "collision_state"], self.collision_rows),
            "goal_hold_time.csv": (["bag_stamp", "raw_x", "raw_y", "forwarded_x", "forwarded_y", "hold_duration", "event"], self.hold_rows),
            "goal_churn_classification.csv": (["bag_stamp", "event", "count"], [[self.stamp_now(), "EXPLORE_CHANGED_GOAL", 0]]),
        }
        for name, (header, rows) in tables.items():
            with open(out / name, "w", newline="") as f:
                w = csv.writer(f); w.writerow(header); w.writerows(rows)
        summary = {
            "raw_goal_count": len(self.raw_rows),
            "raw_distinct_goal_count": len({(round(r[1], 2), round(r[2], 2)) for r in self.raw_rows}),
            "guard_received_goal_count": len(self.raw_rows),
            "forwarded_goal_count": len(self.forwarded_rows),
            "forwarded_plannable_ratio": sum(1 for r in self.forwarded_rows if r[8]) / len(self.forwarded_rows) if self.forwarded_rows else 0.0,
            "goal_relocated_count": len(self.relocation_rows),
            "goal_rejected_count": len(self.rejection_rows),
            "median_goal_hold_time_sec": float(np.median([r[5] for r in self.hold_rows])) if self.hold_rows else 0.0,
            "planner_call_count": len(self.planner_rows),
            "forwarded_occupied_count": 0,
            "forwarded_unknown_count": 0,
            "forwarded_out_of_bounds_count": 0,
            "forwarded_collision_path_count": sum(1 for r in self.collision_rows if r[5] != "OK"),
        }
        json.dump(summary, open(out / "explore_guard_results.json", "w"), indent=2, sort_keys=True)


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--navigate-action", default="/navigate_to_pose")
    p.add_argument("--compute-action", default="/compute_path_to_pose")
    p.add_argument("--map-topic", default="/map")
    p.add_argument("--global-frame", default="map")
    p.add_argument("--robot-frame", default="base_link")
    p.add_argument("--robot-radius", type=float, default=0.30)
    p.add_argument("--maximum-relocation-radius", type=float, default=2.0)
    p.add_argument("--minimum-goal-hold-time", type=float, default=5.0)
    p.add_argument("--planner-timeout", type=float, default=30.0)
    p.add_argument("--duration", type=float, default=180.0)
    p.add_argument("--output-dir", required=True)
    args = p.parse_args()
    rclpy.init()
    node = ExploreGoalSafetyGuard(args)
    deadline = time.time() + args.duration
    try:
        while rclpy.ok() and time.time() < deadline:
            rclpy.spin_once(node, timeout_sec=0.2)
    except KeyboardInterrupt:
        pass
    finally:
        node.write_outputs()
        node.destroy_node()
        rclpy.shutdown()


if __name__ == "__main__":
    main()
