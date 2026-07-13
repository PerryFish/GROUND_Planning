#!/usr/bin/env python3
import argparse
import csv
import math
import time
from pathlib import Path

import rclpy
from geometry_msgs.msg import Twist
from nav2_msgs.action import NavigateToPose
from rclpy.action import ActionServer
from rclpy.executors import MultiThreadedExecutor
from rclpy.node import Node
from visualization_msgs.msg import MarkerArray


class ExploreShadowServer(Node):
    def __init__(self, output_dir: Path, abort_delay: float, action_name: str):
        super().__init__("p10_explore_shadow_action_server")
        self.output_dir = output_dir
        self.abort_delay = abort_delay
        self.goal_csv = open(output_dir / "10_goal_metrics.csv", "w", newline="")
        self.goal_writer = csv.writer(self.goal_csv)
        self.goal_writer.writerow(["seq", "stamp_sec", "frame_id", "x", "y", "yaw", "shadow_result"])
        self.marker_csv = open(output_dir / "10_frontier_metrics.csv", "w", newline="")
        self.marker_writer = csv.writer(self.marker_csv)
        self.marker_writer.writerow(["seq", "stamp_sec", "marker_count", "point_count"])
        self.cmd_csv = open(output_dir / "10_cmd_vel_monitor.csv", "w", newline="")
        self.cmd_writer = csv.writer(self.cmd_csv)
        self.cmd_writer.writerow(["topic", "stamp_sec", "linear_x", "linear_y", "angular_z", "nonzero"])
        self.goal_count = 0
        self.marker_count = 0
        self.nonzero_cmd_vel_count = 0
        self._action_server = ActionServer(self, NavigateToPose, action_name, self.execute_callback)
        self.create_subscription(MarkerArray, "explore/frontiers", self.marker_callback, 10)
        for topic in ("/cmd_vel", "/cmd_vel_nav", "/cmd_vel_smoothed"):
            self.create_subscription(Twist, topic, lambda msg, t=topic: self.cmd_callback(t, msg), 10)

    def execute_callback(self, goal_handle):
        goal = goal_handle.request
        q = goal.pose.pose.orientation
        yaw = math.atan2(2.0 * (q.w * q.z + q.x * q.y), 1.0 - 2.0 * (q.y * q.y + q.z * q.z))
        self.goal_writer.writerow([
            self.goal_count,
            self.get_clock().now().nanoseconds / 1e9,
            goal.pose.header.frame_id,
            goal.pose.pose.position.x,
            goal.pose.pose.position.y,
            yaw,
            "ABORTED_BY_SHADOW_SERVER",
        ])
        self.goal_csv.flush()
        self.goal_count += 1
        time.sleep(self.abort_delay)
        goal_handle.abort()
        return NavigateToPose.Result()

    def marker_callback(self, msg: MarkerArray):
        point_count = sum(len(m.points) for m in msg.markers)
        self.marker_writer.writerow([
            self.marker_count,
            self.get_clock().now().nanoseconds / 1e9,
            len(msg.markers),
            point_count,
        ])
        self.marker_csv.flush()
        self.marker_count += 1

    def cmd_callback(self, topic: str, msg: Twist):
        nonzero = (
            abs(msg.linear.x) > 1e-9
            or abs(msg.linear.y) > 1e-9
            or abs(msg.angular.z) > 1e-9
        )
        if nonzero:
            self.nonzero_cmd_vel_count += 1
        self.cmd_writer.writerow([
            topic,
            self.get_clock().now().nanoseconds / 1e9,
            msg.linear.x,
            msg.linear.y,
            msg.angular.z,
            int(nonzero),
        ])
        self.cmd_csv.flush()

    def close(self):
        for f in (self.goal_csv, self.marker_csv, self.cmd_csv):
            f.flush()
            f.close()


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--output-dir", required=True)
    parser.add_argument("--abort-delay", type=float, default=0.2)
    parser.add_argument("--action-name", default="navigate_to_pose")
    args = parser.parse_args()
    rclpy.init()
    node = ExploreShadowServer(Path(args.output_dir), args.abort_delay, args.action_name)
    executor = MultiThreadedExecutor(num_threads=4)
    executor.add_node(node)
    try:
        executor.spin()
    finally:
        node.close()
        node.destroy_node()
        rclpy.shutdown()


if __name__ == "__main__":
    main()
