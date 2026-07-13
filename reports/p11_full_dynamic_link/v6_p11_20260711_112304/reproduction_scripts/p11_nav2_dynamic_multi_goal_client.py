#!/usr/bin/env python3
import csv
import math
import sys
import time
from pathlib import Path

import rclpy
from geometry_msgs.msg import PoseStamped, Twist
from nav2_msgs.action import ComputePathToPose
from rclpy.action import ActionClient
from rclpy.node import Node


class Client(Node):
    def __init__(self, goals_csv, out_dir):
        super().__init__("p11_nav2_dynamic_multi_goal_client")
        self.cli = ActionClient(self, ComputePathToPose, "/compute_path_to_pose")
        self.out_dir = Path(out_dir)
        self.paths_dir = self.out_dir / "nav2_paths"
        self.paths_dir.mkdir(parents=True, exist_ok=True)
        self.goals = []
        with open(goals_csv) as f:
            for r in csv.DictReader(f):
                self.goals.append((int(r["goal_id"]), float(r["x"]), float(r["y"])))
        self.cmd_rows = []
        for topic in ("/cmd_vel", "/cmd_vel_nav", "/cmd_vel_smoothed"):
            self.create_subscription(Twist, topic, lambda msg, t=topic: self.cmd_cb(t, msg), 10)

    def cmd_cb(self, topic, msg):
        nonzero = int(abs(msg.linear.x) > 1e-9 or abs(msg.linear.y) > 1e-9 or abs(msg.angular.z) > 1e-9)
        self.cmd_rows.append([topic, self.get_clock().now().nanoseconds / 1e9, msg.linear.x, msg.linear.y, msg.angular.z, nonzero])

    def pose(self, x, y):
        p = PoseStamped()
        p.header.frame_id = "map"
        p.header.stamp = self.get_clock().now().to_msg()
        p.pose.position.x = x
        p.pose.position.y = y
        p.pose.orientation.w = 1.0
        return p

    def run(self):
        if not self.cli.wait_for_server(timeout_sec=60):
            raise RuntimeError("ComputePathToPose unavailable")
        rows = []
        for gid, x, y in self.goals[:14]:
            goal = ComputePathToPose.Goal()
            goal.use_start = False
            goal.goal = self.pose(x, y)
            goal.planner_id = "GridBased"
            t0 = time.time()
            fut = self.cli.send_goal_async(goal)
            rclpy.spin_until_future_complete(self, fut, timeout_sec=20)
            gh = fut.result()
            if gh is None or not gh.accepted:
                rows.append([gid, x, y, False, "REJECTED", 0, time.time() - t0, "inf", ""])
                continue
            rf = gh.get_result_async()
            rclpy.spin_until_future_complete(self, rf, timeout_sec=45)
            res = rf.result()
            dt = time.time() - t0
            if res is None:
                rows.append([gid, x, y, False, "NO_RESULT", 0, dt, "inf", ""])
                continue
            path = res.result.path
            length = 0.0
            path_file = self.paths_dir / f"goal_{gid:03d}_nav2_path.csv"
            with open(path_file, "w", newline="") as f:
                w = csv.writer(f)
                w.writerow(["path_index", "x", "y", "yaw", "frame_id"])
                prev = None
                for i, ps in enumerate(path.poses):
                    p = ps.pose.position
                    q = ps.pose.orientation
                    yaw = math.atan2(2 * (q.w * q.z + q.x * q.y), 1 - 2 * (q.y * q.y + q.z * q.z))
                    if prev is not None:
                        length += math.hypot(p.x - prev[0], p.y - prev[1])
                    prev = (p.x, p.y)
                    w.writerow([i, p.x, p.y, yaw, ps.header.frame_id])
            rows.append([gid, x, y, len(path.poses) > 0, "OK" if path.poses else "EMPTY", len(path.poses), dt, length, str(path_file)])
        with open(self.out_dir / "05_nav2_action_results.csv", "w", newline="") as f:
            w = csv.writer(f)
            w.writerow(["goal_id", "goal_x", "goal_y", "success", "status", "path_pose_count", "latency_sec", "path_length_m", "path_file"])
            w.writerows(rows)
        with open(self.out_dir / "05_cmd_vel_monitor.csv", "w", newline="") as f:
            w = csv.writer(f)
            w.writerow(["topic", "stamp_sec", "linear_x", "linear_y", "angular_z", "nonzero"])
            w.writerows(self.cmd_rows)


def main():
    rclpy.init()
    node = Client(sys.argv[1], sys.argv[2])
    try:
        node.run()
    finally:
        node.destroy_node()
        rclpy.shutdown()


if __name__ == "__main__":
    main()
