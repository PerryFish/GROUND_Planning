#!/usr/bin/env python3
import argparse
import json
import os
import sys
import time


ROOT = "/home/nuaa/ZHY/Ground_Explore_v4"
CONFIG = os.path.join(ROOT, "config/real_robot/p2_sensor_only_expected_frames.yaml")
JSON_OUT = os.path.join(ROOT, "reports/real_robot/P2_SENSOR_ONLY_FRAME_ID_REPORT.json")
MD_OUT = os.path.join(ROOT, "reports/real_robot/P2_SENSOR_ONLY_FRAME_ID_REPORT.md")


def load_frames():
    defaults = {
        "odom": "odom",
        "base_link": "base_link",
        "base_footprint": "base_footprint",
        "laser_candidates": ["laser", "base_scan", "laser_frame"],
        "imu_candidates": ["imu_link", "imu"],
    }
    try:
        import yaml
        with open(CONFIG, encoding="utf-8") as f:
            data = yaml.safe_load(f) or {}
        frames = data.get("frames", {})
        out = defaults.copy()
        out.update({k: v for k, v in frames.items() if v})
        return out
    except Exception:
        return defaults


def match_status(value, candidates):
    if value in (None, "", "UNKNOWN", "NOT_RECEIVED"):
        return "UNKNOWN"
    return "YES" if value in candidates else "NO"


def write_outputs(result):
    os.makedirs(os.path.dirname(JSON_OUT), exist_ok=True)
    with open(JSON_OUT, "w", encoding="utf-8") as f:
        json.dump(result, f, indent=2, sort_keys=True)
        f.write("\n")
    with open(MD_OUT, "w", encoding="utf-8") as f:
        f.write("# P2 Sensor-Only Frame ID Report\n\n")
        f.write("GROUND_EXPLORE_V4_P2_SENSOR_ONLY_FRAME_ID_REPORT\n")
        for key, value in result.items():
            if not isinstance(value, (dict, list)):
                f.write(f"{key}={value}\n")
        f.write("\n```json\n")
        f.write(json.dumps(result, indent=2, sort_keys=True))
        f.write("\n```\n")
    print(json.dumps(result, sort_keys=True))


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--timeout-sec", type=float, default=5.0)
    args = parser.parse_args()
    frames = load_frames()

    result = {
        "root": ROOT,
        "real_cmd_vel_published": "NO",
        "scan_frame_id": "NOT_RECEIVED",
        "odom_frame_id": "NOT_RECEIVED",
        "odom_child_frame_id": "NOT_RECEIVED",
        "imu_frame_id": "OPTIONAL_NOT_RECEIVED",
        "scan_frame_matches_tf": "UNKNOWN",
        "odom_frame_matches_tf": "UNKNOWN",
        "odom_child_frame_matches_tf": "UNKNOWN",
        "imu_frame_matches_tf": "UNKNOWN",
        "frame_id_check": "FAIL",
    }

    try:
        import rclpy
        from rclpy.node import Node
        from sensor_msgs.msg import Imu, LaserScan
        from nav_msgs.msg import Odometry
    except Exception as exc:
        result["frame_id_check"] = "NOT_RUNNING"
        result["failure_class"] = f"ROS_IMPORT_FAILED:{exc}"
        write_outputs(result)
        return 0

    class FrameNode(Node):
        def __init__(self):
            super().__init__("ground_explore_p2_sensor_frame_id_check")
            self.scan = None
            self.odom = None
            self.imu = None
            self.create_subscription(LaserScan, "/scan", self.on_scan, 10)
            self.create_subscription(Odometry, "/odom", self.on_odom, 10)
            self.create_subscription(Imu, "/imu", self.on_imu, 10)

        def on_scan(self, msg):
            if self.scan is None:
                self.scan = msg

        def on_odom(self, msg):
            if self.odom is None:
                self.odom = msg

        def on_imu(self, msg):
            if self.imu is None:
                self.imu = msg

    rclpy.init(args=None)
    node = FrameNode()
    graph_seen = False
    deadline = time.time() + args.timeout_sec
    while time.time() < deadline:
        rclpy.spin_once(node, timeout_sec=0.1)
        topics = {name for name, _types in node.get_topic_names_and_types()}
        nodes = set(node.get_node_names())
        if any(topic in topics for topic in ["/scan", "/odom", "/imu", "/tf", "/tf_static"]) or len(nodes - {node.get_name()}) > 0:
            graph_seen = True
        if node.scan is not None and node.odom is not None:
            break

    if node.scan is not None:
        result["scan_frame_id"] = node.scan.header.frame_id or "EMPTY"
    if node.odom is not None:
        result["odom_frame_id"] = node.odom.header.frame_id or "EMPTY"
        result["odom_child_frame_id"] = node.odom.child_frame_id or "EMPTY"
    if node.imu is not None:
        result["imu_frame_id"] = node.imu.header.frame_id or "EMPTY"

    node.destroy_node()
    rclpy.shutdown()

    if not graph_seen and result["scan_frame_id"] == "NOT_RECEIVED" and result["odom_frame_id"] == "NOT_RECEIVED":
        result["frame_id_check"] = "NOT_RUNNING"
        write_outputs(result)
        return 0

    laser_candidates = list(frames.get("laser_candidates", []))
    base_candidates = [frames["base_link"], frames["base_footprint"]]
    imu_candidates = list(frames.get("imu_candidates", []))

    result["scan_frame_matches_tf"] = match_status(result["scan_frame_id"], laser_candidates)
    result["odom_frame_matches_tf"] = match_status(result["odom_frame_id"], [frames["odom"]])
    result["odom_child_frame_matches_tf"] = match_status(result["odom_child_frame_id"], base_candidates)
    result["imu_frame_matches_tf"] = match_status(result["imu_frame_id"], imu_candidates)

    required_ok = (
        result["scan_frame_matches_tf"] == "YES"
        and result["odom_frame_matches_tf"] == "YES"
        and result["odom_child_frame_matches_tf"] == "YES"
    )
    any_required = result["scan_frame_id"] != "NOT_RECEIVED" or result["odom_frame_id"] != "NOT_RECEIVED"
    if required_ok:
        result["frame_id_check"] = "PASS"
    elif any_required:
        result["frame_id_check"] = "PARTIAL"
    else:
        result["frame_id_check"] = "FAIL"

    write_outputs(result)
    return 0


if __name__ == "__main__":
    sys.exit(main())
