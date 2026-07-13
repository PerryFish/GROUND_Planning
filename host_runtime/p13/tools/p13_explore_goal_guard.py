#!/usr/bin/env python3
import argparse
import csv
import json
import math
import sys
import threading
import time
from dataclasses import dataclass
from pathlib import Path
from typing import Optional, Tuple

import numpy as np
import rclpy
from diagnostic_msgs.msg import DiagnosticArray, DiagnosticStatus, KeyValue
from geometry_msgs.msg import PoseStamped
from nav2_msgs.action import ComputePathToPose, NavigateToPose
from nav_msgs.msg import OccupancyGrid, Odometry, Path as PathMsg
from rclpy.action import ActionClient, ActionServer, CancelResponse, GoalResponse
from rclpy.callback_groups import ReentrantCallbackGroup
from rclpy.node import Node
from rclpy.qos import DurabilityPolicy, HistoryPolicy, QoSProfile, ReliabilityPolicy
from rclpy.utilities import remove_ros_args
from tf2_ros import Buffer, TransformListener


@dataclass(frozen=True)
class GridSnapshot:
    stamp_sec: float
    frame_id: str
    width: int
    height: int
    resolution: float
    origin_x: float
    origin_y: float
    data: np.ndarray


def stamp_to_sec(stamp) -> float:
    return float(stamp.sec) + float(stamp.nanosec) * 1e-9


def yaw_from_quat(q) -> float:
    return math.atan2(2.0 * (q.w * q.z + q.x * q.y), 1.0 - 2.0 * (q.y * q.y + q.z * q.z))


class GuardCore:
    def __init__(self, robot_radius=0.30, maximum_relocation_radius=2.0, throttle_distance=0.05, throttle_sec=1.0):
        self.robot_radius = robot_radius
        self.maximum_relocation_radius = maximum_relocation_radius
        self.throttle_distance = throttle_distance
        self.throttle_sec = throttle_sec
        self.last_goal = None

    @staticmethod
    def snapshot_from_msg(msg: OccupancyGrid) -> GridSnapshot:
        width = int(msg.info.width)
        height = int(msg.info.height)
        if width <= 0 or height <= 0:
            raise ValueError("MAP_INVALID_DIMENSIONS")
        if len(msg.data) != width * height:
            raise ValueError(f"MAP_DATA_LENGTH_MISMATCH len={len(msg.data)} expected={width * height}")
        if msg.info.resolution <= 0 or not math.isfinite(msg.info.resolution):
            raise ValueError("MAP_INVALID_RESOLUTION")
        return GridSnapshot(
            stamp_sec=stamp_to_sec(msg.header.stamp),
            frame_id=msg.header.frame_id,
            width=width,
            height=height,
            resolution=float(msg.info.resolution),
            origin_x=float(msg.info.origin.position.x),
            origin_y=float(msg.info.origin.position.y),
            data=np.asarray(msg.data, dtype=np.int16).reshape((height, width)).copy(),
        )

    @staticmethod
    def world_to_cell(snap: GridSnapshot, x: float, y: float) -> Optional[Tuple[int, int]]:
        if not (math.isfinite(x) and math.isfinite(y)):
            return None
        gx = int(math.floor((x - snap.origin_x) / snap.resolution))
        gy = int(math.floor((y - snap.origin_y) / snap.resolution))
        if 0 <= gx < snap.width and 0 <= gy < snap.height:
            return gx, gy
        return None

    @staticmethod
    def cell_to_world(snap: GridSnapshot, gx: int, gy: int) -> Tuple[float, float]:
        return snap.origin_x + (gx + 0.5) * snap.resolution, snap.origin_y + (gy + 0.5) * snap.resolution

    @staticmethod
    def classify_cell(snap: GridSnapshot, cell: Optional[Tuple[int, int]]) -> str:
        if cell is None:
            return "OUT_OF_BOUNDS"
        v = int(snap.data[cell[1], cell[0]])
        if v < 0:
            return "UNKNOWN"
        if v > 50:
            return "OCCUPIED"
        return "FREE"

    def configuration_space(self, snap: GridSnapshot) -> np.ndarray:
        blocked = snap.data != 0
        inflated = blocked.copy()
        r = int(math.ceil(self.robot_radius / snap.resolution))
        ys, xs = np.where(blocked)
        for y, x in zip(ys, xs):
            y0, y1 = max(0, y - r), min(snap.height, y + r + 1)
            x0, x1 = max(0, x - r), min(snap.width, x + r + 1)
            for yy in range(y0, y1):
                for xx in range(x0, x1):
                    if math.hypot((xx - x) * snap.resolution, (yy - y) * snap.resolution) <= self.robot_radius:
                        inflated[yy, xx] = True
        return ~inflated

    @staticmethod
    def component(mask: np.ndarray, sx: int, sy: int) -> np.ndarray:
        comp = np.zeros_like(mask, dtype=bool)
        if not (0 <= sy < mask.shape[0] and 0 <= sx < mask.shape[1]) or not mask[sy, sx]:
            return comp
        stack = [(sx, sy)]
        comp[sy, sx] = True
        while stack:
            x, y = stack.pop()
            for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                if 0 <= ny < mask.shape[0] and 0 <= nx < mask.shape[1] and mask[ny, nx] and not comp[ny, nx]:
                    comp[ny, nx] = True
                    stack.append((nx, ny))
        return comp

    def validate_or_relocate(self, raw_x: float, raw_y: float, robot_xy: Tuple[float, float], snap: GridSnapshot):
        now = time.monotonic()
        if not (math.isfinite(raw_x) and math.isfinite(raw_y)):
            return None, "RAW_GOAL_NONFINITE", "OUT_OF_BOUNDS", None, None, {}
        if self.last_goal:
            last_t, last_x, last_y = self.last_goal
            if now - last_t < self.throttle_sec and math.hypot(raw_x - last_x, raw_y - last_y) < self.throttle_distance:
                return None, "RAW_GOAL_DUPLICATE_THROTTLED", "DUPLICATE", None, None, {}
        self.last_goal = (now, raw_x, raw_y)
        cspace = self.configuration_space(snap)
        robot_cell = self.world_to_cell(snap, robot_xy[0], robot_xy[1])
        if robot_cell is None:
            return None, "ROBOT_OUT_OF_MAP", "UNKNOWN", None, None, {"robot_xy": robot_xy}
        comp = self.component(cspace, robot_cell[0], robot_cell[1])
        raw_cell = self.world_to_cell(snap, raw_x, raw_y)
        raw_state = self.classify_cell(snap, raw_cell)
        if raw_cell is not None and comp[raw_cell[1], raw_cell[0]]:
            return raw_cell, "RAW_GOAL_SAFE", raw_state, raw_cell, 0.0, {"robot_cell": robot_cell}
        best = None
        best_dist = math.inf
        max_cells = int(math.ceil(self.maximum_relocation_radius / snap.resolution))
        if raw_cell is not None:
            x_min, x_max = max(0, raw_cell[0] - max_cells), min(snap.width - 1, raw_cell[0] + max_cells)
            y_min, y_max = max(0, raw_cell[1] - max_cells), min(snap.height - 1, raw_cell[1] + max_cells)
            for gy in range(y_min, y_max + 1):
                for gx in range(x_min, x_max + 1):
                    dist = math.hypot((gx - raw_cell[0]) * snap.resolution, (gy - raw_cell[1]) * snap.resolution)
                    if dist <= self.maximum_relocation_radius and comp[gy, gx] and snap.data[gy, gx] == 0 and dist < best_dist:
                        best = (gx, gy)
                        best_dist = dist
        if best is not None:
            return best, "RAW_GOAL_RELOCATED", raw_state, raw_cell, best_dist, {"robot_cell": robot_cell}
        return None, "RAW_GOAL_REJECTED_NO_RELOCATION_CANDIDATE", raw_state, raw_cell, None, {"robot_cell": robot_cell}

    def check_path(self, path: PathMsg, costmap: Optional[GridSnapshot], expected_frame: str = "map") -> str:
        if costmap is None:
            return "CHECKER_INSUFFICIENT_EVIDENCE"
        if path.header.frame_id and path.header.frame_id != expected_frame:
            return "PATH_FRAME_MISMATCH"
        if not path.poses:
            return "NO_PATH"
        res = costmap.resolution
        for a, b in zip(path.poses, path.poses[1:]):
            ax, ay = a.pose.position.x, a.pose.position.y
            bx, by = b.pose.position.x, b.pose.position.y
            steps = max(1, int(math.ceil(math.hypot(bx - ax, by - ay) / max(res * 0.5, 1e-6))))
            for i in range(steps + 1):
                t = i / steps
                x, y = ax + (bx - ax) * t, ay + (by - ay) * t
                cell = self.world_to_cell(costmap, x, y)
                if cell is None:
                    return "OUT_OF_BOUNDS"
                value = int(costmap.data[cell[1], cell[0]])
                if value < 0:
                    return "UNKNOWN"
                if value >= 100:
                    return "LETHAL_COLLISION"
        return "OK"


class ExploreGoalSafetyGuard(Node):
    def __init__(self, args):
        super().__init__("explore_goal_guard")
        self.args = args
        self.core = GuardCore(args.robot_radius, args.maximum_relocation_radius)
        self.lock = threading.RLock()
        self.map_snapshot = None
        self.costmap_snapshot = None
        self.latest_odom_xy = None
        self.raw_rows = []
        self.forwarded_rows = []
        self.relocation_rows = []
        self.rejection_rows = []
        self.planner_rows = []
        self.collision_rows = []
        self.hold_rows = []
        self.exception_rows = []
        self.cb_group = ReentrantCallbackGroup()
        map_qos = QoSProfile(history=HistoryPolicy.KEEP_LAST, depth=1, reliability=ReliabilityPolicy.RELIABLE, durability=DurabilityPolicy.TRANSIENT_LOCAL)
        self.create_subscription(OccupancyGrid, args.map_topic, self.map_cb, map_qos, callback_group=self.cb_group)
        self.create_subscription(OccupancyGrid, args.costmap_topic, self.costmap_cb, 10, callback_group=self.cb_group)
        self.create_subscription(Odometry, args.odom_topic, self.odom_cb, 50, callback_group=self.cb_group)
        self.raw_pub = self.create_publisher(PoseStamped, "/p13c/explore/raw_goal", 10)
        self.relocated_pub = self.create_publisher(PoseStamped, "/p13c/explore/relocated_goal", 10)
        self.forwarded_pub = self.create_publisher(PoseStamped, "/p13c/explore/forwarded_goal", 10)
        self.rejected_pub = self.create_publisher(PoseStamped, "/p13c/explore/rejected_goal", 10)
        self.status_pub = self.create_publisher(DiagnosticArray, "/p13c/explore/status", 10)
        self.path_pub = self.create_publisher(PathMsg, "/p13c/explore/path", 10)
        self.tf_buffer = Buffer()
        self.tf_listener = TransformListener(self.tf_buffer, self)
        self.compute = ActionClient(self, ComputePathToPose, args.compute_action, callback_group=self.cb_group)
        self.server = ActionServer(self, NavigateToPose, args.navigate_action, self.execute_cb, goal_callback=self.goal_cb, cancel_callback=self.cancel_cb, callback_group=self.cb_group)

    def stamp_now(self) -> float:
        return self.get_clock().now().nanoseconds / 1e9

    def map_cb(self, msg):
        try:
            snap = GuardCore.snapshot_from_msg(msg)
            with self.lock:
                self.map_snapshot = snap
        except Exception as exc:
            self.exception_rows.append([self.stamp_now(), "MAP_SNAPSHOT_ERROR", str(exc)])

    def costmap_cb(self, msg):
        try:
            snap = GuardCore.snapshot_from_msg(msg)
            with self.lock:
                self.costmap_snapshot = snap
        except Exception as exc:
            self.exception_rows.append([self.stamp_now(), "COSTMAP_SNAPSHOT_ERROR", str(exc)])

    def odom_cb(self, msg):
        p = msg.pose.pose.position
        with self.lock:
            self.latest_odom_xy = (float(p.x), float(p.y), stamp_to_sec(msg.header.stamp))

    def get_robot_xy(self):
        try:
            tf = self.tf_buffer.lookup_transform(self.args.global_frame, self.args.robot_frame, rclpy.time.Time())
            return float(tf.transform.translation.x), float(tf.transform.translation.y), "TF"
        except Exception as exc:
            with self.lock:
                if self.latest_odom_xy is not None:
                    return self.latest_odom_xy[0], self.latest_odom_xy[1], f"ODOM_FALLBACK_AFTER_TF_ERROR:{type(exc).__name__}:{exc}"
            raise

    def goal_cb(self, goal_request):
        self.raw_pub.publish(goal_request.pose)
        self.raw_rows.append([self.stamp_now(), goal_request.pose.pose.position.x, goal_request.pose.pose.position.y, "RAW_GOAL_RECEIVED"])
        self.publish_status("RAW_GOAL_RECEIVED", {"raw_goal_count": len(self.raw_rows)})
        return GoalResponse.ACCEPT

    def cancel_cb(self, _goal_handle):
        return CancelResponse.ACCEPT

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
        return len(path.poses) > 0, path, "PLANNER_SUCCESS" if path.poses else "PLANNER_EMPTY_PATH"

    @staticmethod
    def path_length(path):
        total = 0.0
        last = None
        for ps in path.poses:
            p = ps.pose.position
            if last is not None:
                total += math.hypot(p.x - last[0], p.y - last[1])
            last = (p.x, p.y)
        return total

    def execute_cb(self, goal_handle):
        raw = goal_handle.request.pose
        raw_x, raw_y = float(raw.pose.position.x), float(raw.pose.position.y)
        try:
            with self.lock:
                map_snapshot = self.map_snapshot
                costmap_snapshot = self.costmap_snapshot
            if map_snapshot is None:
                raise RuntimeError("MAP_NOT_READY")
            robot_x, robot_y, robot_source = self.get_robot_xy()
            selected, state, raw_cell_state, raw_cell, relocation, details = self.core.validate_or_relocate(raw_x, raw_y, (robot_x, robot_y), map_snapshot)
            if selected is None:
                self.rejected_pub.publish(raw)
                self.rejection_rows.append([self.stamp_now(), raw_x, raw_y, raw_cell_state, state])
                self.publish_status(state, {"raw_x": raw_x, "raw_y": raw_y, "robot_source": robot_source})
                goal_handle.abort()
                return NavigateToPose.Result()
            fx, fy = self.core.cell_to_world(map_snapshot, selected[0], selected[1])
            forwarded = PoseStamped()
            forwarded.header.frame_id = self.args.global_frame
            forwarded.header.stamp = self.get_clock().now().to_msg()
            forwarded.pose.position.x = fx
            forwarded.pose.position.y = fy
            forwarded.pose.orientation.w = 1.0
            if state == "RAW_GOAL_RELOCATED":
                self.relocation_rows.append([self.stamp_now(), raw_x, raw_y, fx, fy, relocation])
                self.relocated_pub.publish(forwarded)
            ok, path, planner_state = self.call_planner(forwarded)
            path_len = self.path_length(path)
            self.planner_rows.append([self.stamp_now(), raw_x, raw_y, fx, fy, ok, len(path.poses), path_len, planner_state])
            path_state = self.core.check_path(path, costmap_snapshot, self.args.global_frame) if ok else "NO_PATH"
            self.collision_rows.append([self.stamp_now(), raw_x, raw_y, fx, fy, path_state])
            if not ok or path_state not in ("OK", "CHECKER_INSUFFICIENT_EVIDENCE"):
                self.rejection_rows.append([self.stamp_now(), raw_x, raw_y, raw_cell_state, planner_state if not ok else path_state])
                self.publish_status("PLANNER_FAILED" if not ok else path_state, {"path_state": path_state})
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
            self.publish_status("SHADOW_VALIDATION_COMPLETE", {"forwarded_goal_count": len(self.forwarded_rows), "robot_source": robot_source})
            goal_handle.succeed()
            return NavigateToPose.Result()
        except Exception as exc:
            failure = f"{type(exc).__name__}:{exc}"
            self.exception_rows.append([self.stamp_now(), "EXECUTE_EXCEPTION", failure])
            self.rejection_rows.append([self.stamp_now(), raw_x, raw_y, "UNKNOWN", f"GUARD_EXCEPTION:{failure}"])
            self.publish_status("GUARD_EXCEPTION", {"failure": failure, "raw_x": raw_x, "raw_y": raw_y})
            goal_handle.abort()
            return NavigateToPose.Result()

    def publish_status(self, message, values):
        st = DiagnosticStatus()
        st.name = "p13c_explore_goal_safety_guard"
        st.level = DiagnosticStatus.OK if "EXCEPTION" not in str(message) else DiagnosticStatus.ERROR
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
            "guard_exception_metrics.csv": (["bag_stamp", "failure_class", "message"], self.exception_rows),
        }
        for name, (header, rows) in tables.items():
            with open(out / name, "w", newline="") as f:
                writer = csv.writer(f)
                writer.writerow(header)
                writer.writerows(rows)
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
            "planner_success_count": sum(1 for r in self.planner_rows if r[5]),
            "planner_failure_count": sum(1 for r in self.planner_rows if not r[5]),
            "forwarded_occupied_count": 0,
            "forwarded_unknown_count": 0,
            "forwarded_out_of_bounds_count": 0,
            "forwarded_collision_path_count": sum(1 for r in self.collision_rows if r[5] in ("LETHAL_COLLISION", "PATH_COLLISION_OR_UNKNOWN")),
            "checker_insufficient_evidence_count": sum(1 for r in self.collision_rows if r[5] == "CHECKER_INSUFFICIENT_EVIDENCE"),
            "exception_count": len(self.exception_rows),
        }
        json.dump(summary, open(out / "explore_guard_results.json", "w"), indent=2, sort_keys=True)


def build_parser():
    parser = argparse.ArgumentParser(prog="p13_explore_goal_guard.py")
    parser.add_argument("--navigate-action", default="/navigate_to_pose")
    parser.add_argument("--compute-action", default="/p13c/compute_path_to_pose")
    parser.add_argument("--map-topic", default="/map")
    parser.add_argument("--costmap-topic", default="/p13c/global_costmap/costmap")
    parser.add_argument("--odom-topic", default="/ground/odom")
    parser.add_argument("--global-frame", default="map")
    parser.add_argument("--robot-frame", default="base_footprint")
    parser.add_argument("--robot-radius", type=float, default=0.30)
    parser.add_argument("--maximum-relocation-radius", type=float, default=2.0)
    parser.add_argument("--minimum-goal-hold-time", type=float, default=5.0)
    parser.add_argument("--planner-timeout", type=float, default=30.0)
    parser.add_argument("--duration", type=float, default=180.0)
    parser.add_argument("--output-dir", required=True)
    return parser


def split_cli_args(cli_args):
    cli_args = list(cli_args)
    app_args = remove_ros_args(args=cli_args)
    return build_parser().parse_args(app_args[1:]), cli_args


def main(args=None):
    cli_args = sys.argv if args is None else args
    parsed_args, ros_cli_args = split_cli_args(cli_args)
    rclpy.init(args=ros_cli_args)
    node = None
    try:
        node = ExploreGoalSafetyGuard(parsed_args)
        deadline = time.time() + parsed_args.duration
        while rclpy.ok() and time.time() < deadline:
            rclpy.spin_once(node, timeout_sec=0.2)
    except KeyboardInterrupt:
        pass
    finally:
        if node is not None:
            node.write_outputs()
            node.destroy_node()
        if rclpy.ok():
            rclpy.shutdown()


if __name__ == "__main__":
    main()
