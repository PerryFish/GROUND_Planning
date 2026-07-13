#!/usr/bin/env python3
import argparse
import os
from pathlib import Path
import time

import rclpy
from geometry_msgs.msg import PoseStamped
from nav_msgs.msg import OccupancyGrid, Odometry, Path as NavPath
from rclpy.node import Node
from rclpy.qos import QoSProfile, ReliabilityPolicy
from rosgraph_msgs.msg import Clock
from sensor_msgs.msg import PointCloud2
from tf2_msgs.msg import TFMessage
from visualization_msgs.msg import MarkerArray


class RuntimeMonitor(Node):
    def __init__(self, output_env):
        super().__init__("p13q_runtime_monitor")
        self.output_env = Path(output_env)
        self.started = time.monotonic()
        self.last_clock_change = self.started
        self.clock_latest = None
        self.counts = {
            "clock": 0,
            "cloud_registered": 0,
            "ground_odom": 0,
            "map": 0,
            "tf": 0,
            "frontier": 0,
            "raw_goal": 0,
            "forwarded_goal": 0,
            "planner_path": 0,
        }
        sensor_qos = QoSProfile(depth=10, reliability=ReliabilityPolicy.BEST_EFFORT)
        self.create_subscription(Clock, "/clock", self.clock_cb, sensor_qos)
        self.create_subscription(PointCloud2, "/cloud_registered", self.counter("cloud_registered"), sensor_qos)
        self.create_subscription(Odometry, "/ground/odom", self.counter("ground_odom"), sensor_qos)
        self.create_subscription(OccupancyGrid, "/map", self.counter("map"), 10)
        self.create_subscription(TFMessage, "/tf", self.counter("tf"), sensor_qos)
        self.create_subscription(MarkerArray, "/p13c/explore/frontiers", self.counter("frontier"), 10)
        self.create_subscription(PoseStamped, "/p13c/explore/raw_goal", self.counter("raw_goal"), 10)
        self.create_subscription(PoseStamped, "/p13c/explore/forwarded_goal", self.counter("forwarded_goal"), 10)
        self.create_subscription(NavPath, "/p13c/explore/path", self.counter("planner_path"), 10)
        self.create_timer(1.0, self.write)

    def counter(self, name):
        def callback(_message):
            self.counts[name] += 1
        return callback

    def clock_cb(self, message):
        value = message.clock.sec + message.clock.nanosec * 1e-9
        if self.clock_latest is None or value != self.clock_latest:
            self.last_clock_change = time.monotonic()
        self.clock_latest = value
        self.counts["clock"] += 1

    def write(self):
        now = time.monotonic()
        values = {
            **{f"{name}_message_count": count for name, count in self.counts.items()},
            "clock_latest": "NONE" if self.clock_latest is None else f"{self.clock_latest:.9f}",
            "clock_stall_wall_sec": f"{now - self.last_clock_change:.3f}",
            "monitor_wall_elapsed_sec": f"{now - self.started:.3f}",
        }
        self.output_env.parent.mkdir(parents=True, exist_ok=True)
        temporary = self.output_env.with_name(f"{self.output_env.name}.tmp.{os.getpid()}")
        temporary.write_text("".join(f"{key}={value}\n" for key, value in values.items()), encoding="ascii")
        temporary.replace(self.output_env)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--output-env", required=True)
    args = parser.parse_args()
    rclpy.init()
    node = RuntimeMonitor(args.output_env)
    try:
        rclpy.spin(node)
    except KeyboardInterrupt:
        pass
    finally:
        node.write()
        node.destroy_node()
        if rclpy.ok():
            rclpy.shutdown()


if __name__ == "__main__":
    main()
