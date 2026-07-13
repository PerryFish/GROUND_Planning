#!/usr/bin/env python3
import argparse
import csv
import json
import math
import time
from pathlib import Path

import numpy as np
import rclpy
from geometry_msgs.msg import PoseStamped
from nav2_msgs.action import ComputePathToPose
from nav_msgs.msg import OccupancyGrid, Path as PathMsg
from rclpy.action import ActionClient
from rclpy.node import Node
from rclpy.qos import DurabilityPolicy, HistoryPolicy, QoSProfile, ReliabilityPolicy
from tf2_ros import Buffer, TransformListener


class Nav2OnlineGoalClient(Node):
    def __init__(self, args):
        super().__init__("p13_nav2_online_goal_client")
        self.args = args
        self.map_msg = None
        qos = QoSProfile(history=HistoryPolicy.KEEP_LAST, depth=1, reliability=ReliabilityPolicy.RELIABLE, durability=DurabilityPolicy.TRANSIENT_LOCAL)
        self.create_subscription(OccupancyGrid, args.map_topic, self.map_cb, qos)
        self.path_pub = self.create_publisher(PathMsg, "/p13/planner_paths", 10)
        self.client = ActionClient(self, ComputePathToPose, args.action_name)
        self.tf_buffer = Buffer()
        self.tf_listener = TransformListener(self.tf_buffer, self)

    def map_cb(self, msg):
        self.map_msg = msg

    def wait_ready(self):
        deadline = time.time() + self.args.timeout
        while rclpy.ok() and time.time() < deadline:
            rclpy.spin_once(self, timeout_sec=0.2)
            if self.map_msg is not None and self.client.wait_for_server(timeout_sec=0.1):
                try:
                    self.tf_buffer.lookup_transform(self.args.global_frame, self.args.robot_frame, rclpy.time.Time())
                    return True
                except Exception:
                    pass
        return False

    def world_to_cell(self, x, y):
        m = self.map_msg
        cx = int(math.floor((x - m.info.origin.position.x) / m.info.resolution))
        cy = int(math.floor((y - m.info.origin.position.y) / m.info.resolution))
        if 0 <= cx < m.info.width and 0 <= cy < m.info.height:
            return cx, cy
        return None

    def configuration_space(self, grid):
        res = self.map_msg.info.resolution
        r = int(math.ceil(self.args.footprint_radius / res))
        blocked = grid != 0
        inflated = blocked.copy()
        ys, xs = np.where(blocked)
        for y, x in zip(ys, xs):
            for yy in range(max(0, y - r), min(grid.shape[0], y + r + 1)):
                for xx in range(max(0, x - r), min(grid.shape[1], x + r + 1)):
                    if math.hypot((xx - x) * res, (yy - y) * res) <= self.args.footprint_radius:
                        inflated[yy, xx] = True
        return ~inflated

    @staticmethod
    def component(mask, sx, sy):
        comp = np.zeros_like(mask, dtype=bool)
        if not mask[sy, sx]:
            return comp
        stack = [(sx, sy)]; comp[sy, sx] = True
        while stack:
            x, y = stack.pop()
            for nx, ny in ((x+1,y),(x-1,y),(x,y+1),(x,y-1)):
                if 0 <= ny < mask.shape[0] and 0 <= nx < mask.shape[1] and mask[ny,nx] and not comp[ny,nx]:
                    comp[ny,nx] = True; stack.append((nx,ny))
        return comp

    def select_goals(self):
        tf = self.tf_buffer.lookup_transform(self.args.global_frame, self.args.robot_frame, rclpy.time.Time())
        rx, ry = tf.transform.translation.x, tf.transform.translation.y
        start = self.world_to_cell(rx, ry)
        grid = np.asarray(self.map_msg.data, dtype=np.int16).reshape((self.map_msg.info.height, self.map_msg.info.width))
        cspace = self.configuration_space(grid)
        comp = self.component(cspace, start[0], start[1])
        ys, xs = np.where(comp)
        candidates = list(zip(xs.tolist(), ys.tolist()))
        candidates.sort(key=lambda p: math.hypot(p[0]-start[0], p[1]-start[1]), reverse=True)
        selected = []
        min_spacing = max(1, int(1.5 / self.map_msg.info.resolution))
        for p in candidates:
            dist = math.hypot(p[0]-start[0], p[1]-start[1]) * self.map_msg.info.resolution
            if dist < 1.0:
                continue
            if all(math.hypot(p[0]-q[0], p[1]-q[1]) >= min_spacing for q in selected):
                selected.append(p)
            if len(selected) >= self.args.goal_count:
                break
        return (rx, ry), selected

    def send_goal(self, gid, cell):
        x = self.map_msg.info.origin.position.x + (cell[0] + 0.5) * self.map_msg.info.resolution
        y = self.map_msg.info.origin.position.y + (cell[1] + 0.5) * self.map_msg.info.resolution
        goal = ComputePathToPose.Goal()
        goal.goal = PoseStamped()
        goal.goal.header.frame_id = self.args.global_frame
        goal.goal.header.stamp = self.get_clock().now().to_msg()
        goal.goal.pose.position.x = float(x)
        goal.goal.pose.position.y = float(y)
        goal.goal.pose.orientation.w = 1.0
        goal.planner_id = "GridBased"
        goal.use_start = False
        t0 = time.time()
        future = self.client.send_goal_async(goal)
        rclpy.spin_until_future_complete(self, future, timeout_sec=self.args.action_timeout)
        gh = future.result()
        if gh is None or not gh.accepted:
            return {"goal_id": gid, "x": x, "y": y, "accepted": False, "success": False}
        result_future = gh.get_result_async()
        rclpy.spin_until_future_complete(self, result_future, timeout_sec=self.args.action_timeout)
        res = result_future.result()
        ok = res is not None and len(res.result.path.poses) > 0
        path = res.result.path if res else PathMsg()
        self.path_pub.publish(path)
        path_file = Path(self.args.paths_dir) / f"goal_{gid:03d}_path.csv"
        path_file.parent.mkdir(parents=True, exist_ok=True)
        length = 0.0
        with open(path_file, "w", newline="") as f:
            w = csv.writer(f); w.writerow(["index", "x", "y", "yaw"])
            last = None
            for i, ps in enumerate(path.poses):
                px, py = ps.pose.position.x, ps.pose.position.y
                if last:
                    length += math.hypot(px-last[0], py-last[1])
                last = (px, py)
                w.writerow([i, px, py, 0.0])
        endpoint_error = math.hypot((last[0]-x), (last[1]-y)) if ok and last else math.inf
        return {"goal_id": gid, "x": x, "y": y, "accepted": True, "success": ok, "pose_count": len(path.poses), "path_length_m": length, "endpoint_error_m": endpoint_error, "latency_sec": time.time()-t0, "path_file": str(path_file)}


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--map-topic", default="/map")
    p.add_argument("--action-name", default="/compute_path_to_pose")
    p.add_argument("--global-frame", default="map")
    p.add_argument("--robot-frame", default="base_link")
    p.add_argument("--footprint-radius", type=float, default=0.30)
    p.add_argument("--goal-count", type=int, default=10)
    p.add_argument("--timeout", type=float, default=120.0)
    p.add_argument("--action-timeout", type=float, default=30.0)
    p.add_argument("--results-json", required=True)
    p.add_argument("--results-csv", required=True)
    p.add_argument("--paths-dir", required=True)
    args = p.parse_args()
    rclpy.init()
    node = Nav2OnlineGoalClient(args)
    results = []
    if node.wait_ready():
        _, goals = node.select_goals()
        for i, cell in enumerate(goals):
            results.append(node.send_goal(i, cell))
    success = sum(1 for r in results if r.get("success"))
    out = {"valid_goal_count": len(results), "success_count": success, "success_rate": success / len(results) if results else 0.0, "results": results}
    Path(args.results_json).parent.mkdir(parents=True, exist_ok=True)
    json.dump(out, open(args.results_json, "w"), indent=2, sort_keys=True)
    with open(args.results_csv, "w", newline="") as f:
        keys = sorted({k for r in results for k in r} or {"goal_id"})
        w = csv.DictWriter(f, fieldnames=keys); w.writeheader(); w.writerows(results)
    node.destroy_node(); rclpy.shutdown()
    raise SystemExit(0 if len(results) >= 10 and success / max(1, len(results)) >= 0.9 else 2)


if __name__ == "__main__":
    main()
