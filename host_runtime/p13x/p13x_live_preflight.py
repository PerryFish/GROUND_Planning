#!/usr/bin/env python3
import argparse
import json
from pathlib import Path
import time

import rclpy
from nav_msgs.msg import Odometry
from rclpy.node import Node
from rclpy.qos import QoSProfile, ReliabilityPolicy
from sensor_msgs.msg import PointCloud2
from tf2_ros import Buffer, TransformListener


def stamp(message):
    return message.header.stamp.sec + message.header.stamp.nanosec * 1e-9


class Preflight(Node):
    def __init__(self):
        super().__init__("p13x_live_sensor_preflight")
        self.started = time.monotonic()
        self.cloud_count = 0
        self.odom_count = 0
        self.cloud_first = self.cloud_last = None
        self.odom_first = self.odom_last = None
        self.cloud_frame = self.odom_frame = ""
        qos = QoSProfile(depth=50, reliability=ReliabilityPolicy.BEST_EFFORT)
        self.create_subscription(PointCloud2, "/cloud_registered", self.cloud_cb, qos)
        self.create_subscription(Odometry, "/aft_mapped_to_init", self.odom_cb, qos)
        self.tf_buffer = Buffer()
        self.tf_listener = TransformListener(self.tf_buffer, self)

    def cloud_cb(self, message):
        value = stamp(message)
        self.cloud_count += 1
        self.cloud_first = value if self.cloud_first is None else self.cloud_first
        self.cloud_last = value
        self.cloud_frame = message.header.frame_id

    def odom_cb(self, message):
        value = stamp(message)
        self.odom_count += 1
        self.odom_first = value if self.odom_first is None else self.odom_first
        self.odom_last = value
        self.odom_frame = message.header.frame_id

    def result(self):
        elapsed = max(time.monotonic() - self.started, 1e-6)
        cloud_publishers = len(self.get_publishers_info_by_topic("/cloud_registered"))
        odom_publishers = len(self.get_publishers_info_by_topic("/aft_mapped_to_init"))
        try:
            self.tf_buffer.lookup_transform("map", "base_footprint", rclpy.time.Time())
            tf_ready = True
        except Exception:
            tf_ready = False
        delta = None if self.cloud_last is None or self.odom_last is None else abs(self.cloud_last - self.odom_last)
        passed = (
            cloud_publishers >= 1 and odom_publishers >= 1 and self.cloud_count >= 3 and self.odom_count >= 3
            and bool(self.cloud_frame) and bool(self.odom_frame)
            and self.cloud_last > self.cloud_first and self.odom_last > self.odom_first
            and delta is not None and delta <= 0.25 and tf_ready
        )
        return {
            "cloud_publisher_count": cloud_publishers,
            "localization_publisher_count": odom_publishers,
            "cloud_count": self.cloud_count, "localization_count": self.odom_count,
            "cloud_frequency_hz": self.cloud_count / elapsed,
            "localization_frequency_hz": self.odom_count / elapsed,
            "cloud_frame_id": self.cloud_frame, "localization_frame_id": self.odom_frame,
            "cloud_stamp_advancing": bool(self.cloud_first is not None and self.cloud_last > self.cloud_first),
            "localization_stamp_advancing": bool(self.odom_first is not None and self.odom_last > self.odom_first),
            "cloud_localization_delta_sec": delta,
            "map_to_base_footprint_ready": tf_ready,
            "result": "PASS" if passed else "LIVE_SENSOR_CONTRACT_NOT_READY",
        }


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--timeout", type=float, default=20.0)
    parser.add_argument("--output-json", required=True)
    args = parser.parse_args()
    rclpy.init()
    node = Preflight()
    deadline = time.monotonic() + args.timeout
    result = node.result()
    try:
        while rclpy.ok() and time.monotonic() < deadline:
            rclpy.spin_once(node, timeout_sec=0.2)
            result = node.result()
            if result["result"] == "PASS":
                break
        Path(args.output_json).write_text(json.dumps(result, indent=2, sort_keys=True), encoding="utf-8")
        print(json.dumps(result, indent=2, sort_keys=True))
        raise SystemExit(0 if result["result"] == "PASS" else 81)
    finally:
        node.destroy_node()
        if rclpy.ok():
            rclpy.shutdown()


if __name__ == "__main__":
    main()
