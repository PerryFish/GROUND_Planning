#!/usr/bin/env python3
import argparse
import json
import os
import sys
import time


ROOT = "/home/nuaa/ZHY/Ground_Explore_v4"
CONFIG = os.path.join(ROOT, "config/real_robot/p2_sensor_only_expected_frames.yaml")
JSON_OUT = os.path.join(ROOT, "reports/real_robot/P2_SENSOR_ONLY_TF_REPORT.json")
MD_OUT = os.path.join(ROOT, "reports/real_robot/P2_SENSOR_ONLY_TF_REPORT.md")


def load_frames():
    defaults = {
        "map": "map",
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


def write_outputs(result):
    os.makedirs(os.path.dirname(JSON_OUT), exist_ok=True)
    with open(JSON_OUT, "w", encoding="utf-8") as f:
        json.dump(result, f, indent=2, sort_keys=True)
        f.write("\n")
    with open(MD_OUT, "w", encoding="utf-8") as f:
        f.write("# P2 Sensor-Only TF Report\n\n")
        f.write("GROUND_EXPLORE_V4_P2_SENSOR_ONLY_TF_REPORT\n")
        for key, value in result.items():
            if not isinstance(value, (dict, list)):
                f.write(f"{key}={value}\n")
        f.write("\n```json\n")
        f.write(json.dumps(result, indent=2, sort_keys=True))
        f.write("\n```\n")
    print(json.dumps(result, sort_keys=True))


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--timeout-sec", type=float, default=10.0)
    args = parser.parse_args()

    frames = load_frames()
    result = {
        "root": ROOT,
        "real_cmd_vel_published": "NO",
        "odom_to_base": "FAIL",
        "base_to_laser": "FAIL",
        "map_to_odom": "OPTIONAL_MISSING",
        "base_to_imu": "OPTIONAL_MISSING",
        "selected_base_frame": "NONE",
        "selected_laser_frame": "NONE",
        "selected_imu_frame": "NONE",
        "tf_check": "FAIL",
        "checked_transforms": {},
    }

    try:
        import rclpy
        from rclpy.duration import Duration
        from rclpy.node import Node
        from rclpy.time import Time
        import tf2_ros
    except Exception as exc:
        result["tf_check"] = "NOT_RUNNING"
        result["failure_class"] = f"ROS_IMPORT_FAILED:{exc}"
        write_outputs(result)
        return 0

    class AuditNode(Node):
        def __init__(self):
            super().__init__("ground_explore_p2_sensor_tf_check")
            self.buffer = tf2_ros.Buffer()
            self.listener = tf2_ros.TransformListener(self.buffer, self)

    rclpy.init(args=None)
    node = AuditNode()

    odom = frames["odom"]
    bases = [frames["base_link"], frames["base_footprint"]]
    lasers = list(frames.get("laser_candidates", []))
    imus = list(frames.get("imu_candidates", []))
    map_frame = frames["map"]

    checks = [(map_frame, odom, "map_to_odom")]
    for base in bases:
        checks.append((odom, base, "odom_to_base"))
        for laser in lasers:
            checks.append((base, laser, "base_to_laser"))
        for imu in imus:
            checks.append((base, imu, "base_to_imu"))

    seen = {f"{parent}->{child}": "NOT_FOUND" for parent, child, _kind in checks}
    graph_seen = False
    deadline = time.time() + args.timeout_sec

    while time.time() < deadline:
        rclpy.spin_once(node, timeout_sec=0.1)
        topics = {name for name, _types in node.get_topic_names_and_types()}
        nodes = set(node.get_node_names())
        if "/tf" in topics or "/tf_static" in topics or len(nodes - {node.get_name()}) > 0:
            graph_seen = True
        for parent, child, _kind in checks:
            key = f"{parent}->{child}"
            if seen[key] == "PASS":
                continue
            try:
                node.buffer.lookup_transform(parent, child, Time(), timeout=Duration(seconds=0.05))
                seen[key] = "PASS"
            except Exception:
                pass

    node.destroy_node()
    rclpy.shutdown()

    result["checked_transforms"] = seen
    if not graph_seen and all(value != "PASS" for value in seen.values()):
        result["tf_check"] = "NOT_RUNNING"
        write_outputs(result)
        return 0

    for base in bases:
        if seen.get(f"{odom}->{base}") == "PASS":
            result["odom_to_base"] = "PASS"
            result["selected_base_frame"] = base
            break

    selected_base = result["selected_base_frame"] if result["selected_base_frame"] != "NONE" else bases[0]
    for base in bases:
        for laser in lasers:
            if seen.get(f"{base}->{laser}") == "PASS":
                result["base_to_laser"] = "PASS"
                result["selected_base_frame"] = base if result["selected_base_frame"] == "NONE" else result["selected_base_frame"]
                result["selected_laser_frame"] = laser
                selected_base = base
                break
        if result["base_to_laser"] == "PASS":
            break

    if seen.get(f"{map_frame}->{odom}") == "PASS":
        result["map_to_odom"] = "PASS"

    for imu in imus:
        if seen.get(f"{selected_base}->{imu}") == "PASS" or any(seen.get(f"{base}->{imu}") == "PASS" for base in bases):
            result["base_to_imu"] = "PASS"
            result["selected_imu_frame"] = imu
            break

    if result["odom_to_base"] == "PASS" and result["base_to_laser"] == "PASS":
        result["tf_check"] = "PASS"
    elif result["odom_to_base"] == "PASS" or result["base_to_laser"] == "PASS":
        result["tf_check"] = "PARTIAL"
    else:
        result["tf_check"] = "FAIL"

    write_outputs(result)
    return 0


if __name__ == "__main__":
    sys.exit(main())
