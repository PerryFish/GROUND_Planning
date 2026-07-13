#!/usr/bin/env python3
import argparse
import os
from pathlib import Path
import time

import rclpy
from geometry_msgs.msg import PoseStamped
from nav_msgs.msg import OccupancyGrid, Odometry, Path as NavPath
from rclpy.node import Node
from rclpy.qos import DurabilityPolicy, QoSProfile, ReliabilityPolicy
from rosgraph_msgs.msg import Clock
from sensor_msgs.msg import PointCloud2
from tf2_msgs.msg import TFMessage
from tf2_ros import Buffer, TransformListener
from visualization_msgs.msg import MarkerArray


class Monitor(Node):
    def __init__(self, output):
        super().__init__("p13x_endurance_monitor")
        self.output = Path(output)
        self.started = time.monotonic()
        self.last_clock_change = self.started
        self.clock = None
        self.raw_distinct = set()
        self.tf_attempts = 0
        self.tf_success = 0
        self.counts = {name: 0 for name in (
            "clock", "cloud_registered", "ground_odom", "map", "tf", "frontier",
            "raw_goal", "forwarded_goal", "planner_path",
        )}
        sensor = QoSProfile(depth=50, reliability=ReliabilityPolicy.BEST_EFFORT)
        latched = QoSProfile(depth=1, reliability=ReliabilityPolicy.RELIABLE, durability=DurabilityPolicy.TRANSIENT_LOCAL)
        self.create_subscription(Clock, "/clock", self.clock_cb, sensor)
        self.create_subscription(PointCloud2, "/cloud_registered", self.counter("cloud_registered"), sensor)
        self.create_subscription(Odometry, "/ground/odom", self.counter("ground_odom"), sensor)
        self.create_subscription(OccupancyGrid, "/map", self.counter("map"), latched)
        self.create_subscription(TFMessage, "/tf", self.counter("tf"), sensor)
        self.create_subscription(MarkerArray, "/p13c/explore/frontiers", self.counter("frontier"), 10)
        self.create_subscription(PoseStamped, "/p13c/explore/raw_goal", self.raw_cb, 10)
        self.create_subscription(PoseStamped, "/p13c/explore/forwarded_goal", self.counter("forwarded_goal"), 10)
        self.create_subscription(NavPath, "/p13c/explore/path", self.counter("planner_path"), 10)
        self.tf_buffer = Buffer()
        self.tf_listener = TransformListener(self.tf_buffer, self)
        self.create_timer(1.0, self.tick)

    def counter(self, name):
        def callback(_message):
            self.counts[name] += 1
        return callback

    def raw_cb(self, message):
        self.counts["raw_goal"] += 1
        p = message.pose.position
        self.raw_distinct.add((round(float(p.x), 2), round(float(p.y), 2)))

    def clock_cb(self, message):
        value = message.clock.sec + message.clock.nanosec * 1e-9
        if self.clock is None or value != self.clock:
            self.last_clock_change = time.monotonic()
        self.clock = value
        self.counts["clock"] += 1

    def tick(self):
        if self.counts["map"] > 0 and self.clock is not None:
            self.tf_attempts += 1
            try:
                self.tf_buffer.lookup_transform("map", "base_footprint", rclpy.time.Time())
                self.tf_success += 1
            except Exception:
                pass
        now = time.monotonic()
        values = {f"{key}_count": value for key, value in self.counts.items()}
        values.update(
            raw_distinct_goal_count=len(self.raw_distinct),
            clock_latest="NONE" if self.clock is None else f"{self.clock:.9f}",
            clock_stall_wall_sec=f"{now - self.last_clock_change:.3f}",
            tf_lookup_attempt_count=self.tf_attempts,
            tf_lookup_success_count=self.tf_success,
            monitor_wall_elapsed_sec=f"{now - self.started:.3f}",
        )
        self.output.parent.mkdir(parents=True, exist_ok=True)
        temporary = self.output.with_name(f"{self.output.name}.tmp.{os.getpid()}")
        temporary.write_text("".join(f"{key}={value}\n" for key, value in values.items()), encoding="ascii")
        temporary.replace(self.output)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--output-env", required=True)
    args = parser.parse_args()
    rclpy.init()
    node = Monitor(args.output_env)
    try:
        rclpy.spin(node)
    except KeyboardInterrupt:
        pass
    finally:
        node.tick()
        node.destroy_node()
        if rclpy.ok():
            rclpy.shutdown()


if __name__ == "__main__":
    main()
