#!/usr/bin/env python3
import argparse
import json
import os
import sys
import time


ROOT = "/home/nuaa/ZHY/Ground_Explore_v4"
JSON_OUT = os.path.join(ROOT, "reports/real_robot/P1_REAL_ROBOT_TF_AUDIT_RUNTIME.json")
MD_OUT = os.path.join(ROOT, "reports/real_robot/P1_REAL_ROBOT_TF_AUDIT_RUNTIME.md")


def write_outputs(result):
    os.makedirs(os.path.dirname(JSON_OUT), exist_ok=True)
    with open(JSON_OUT, "w", encoding="utf-8") as f:
        json.dump(result, f, indent=2, sort_keys=True)
        f.write("\n")
    with open(MD_OUT, "w", encoding="utf-8") as f:
        f.write("# P1 Real Robot TF Audit Runtime\n\n")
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

    result = {
        "root": ROOT,
        "real_cmd_vel_published": "NO",
        "odom_base_tf": "NOT_FOUND",
        "base_laser_tf": "NOT_FOUND",
        "map_odom_tf": "OPTIONAL_MISSING",
        "base_imu_tf": "OPTIONAL_MISSING",
        "tf_audit_result": "FAIL",
        "checked_transforms": {},
    }

    try:
        import rclpy
        from rclpy.duration import Duration
        from rclpy.node import Node
        from rclpy.time import Time
        import tf2_ros
    except Exception as exc:
        result["tf_audit_result"] = "NOT_RUNNING"
        result["failure_class"] = f"ROS_IMPORT_FAILED:{exc}"
        write_outputs(result)
        return 0

    class AuditNode(Node):
        def __init__(self):
            super().__init__("ground_explore_p1_real_robot_tf_audit")
            self.buffer = tf2_ros.Buffer()
            self.listener = tf2_ros.TransformListener(self.buffer, self)

    rclpy.init(args=None)
    node = AuditNode()

    deadline = time.time() + args.timeout_sec
    checks = [
        ("map", "odom", "optional"),
        ("odom", "base_link", "required_odom_base"),
        ("odom", "base_footprint", "required_odom_base"),
        ("base_link", "laser", "required_base_laser"),
        ("base_footprint", "laser", "required_base_laser"),
        ("base_link", "imu_link", "optional"),
    ]
    seen = {f"{parent}->{child}": "NOT_FOUND" for parent, child, _ in checks}

    graph_seen = False
    while time.time() < deadline:
        rclpy.spin_once(node, timeout_sec=0.1)
        topics = {name for name, _types in node.get_topic_names_and_types()}
        nodes = {name for name in node.get_node_names()}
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
    if not graph_seen and all(value == "NOT_FOUND" for value in seen.values()):
        result["tf_audit_result"] = "NOT_RUNNING"
        write_outputs(result)
        return 0

    odom_base_ok = seen["odom->base_link"] == "PASS" or seen["odom->base_footprint"] == "PASS"
    base_laser_ok = seen["base_link->laser"] == "PASS" or seen["base_footprint->laser"] == "PASS"
    map_odom_ok = seen["map->odom"] == "PASS"
    base_imu_ok = seen["base_link->imu_link"] == "PASS"

    result["odom_base_tf"] = "PASS" if odom_base_ok else "FAIL"
    result["base_laser_tf"] = "PASS" if base_laser_ok else "FAIL"
    result["map_odom_tf"] = "PASS" if map_odom_ok else "OPTIONAL_MISSING"
    result["base_imu_tf"] = "PASS" if base_imu_ok else "OPTIONAL_MISSING"

    if odom_base_ok and base_laser_ok:
        result["tf_audit_result"] = "PASS"
    elif odom_base_ok or base_laser_ok:
        result["tf_audit_result"] = "PARTIAL"
    else:
        result["tf_audit_result"] = "FAIL"

    write_outputs(result)
    return 0


if __name__ == "__main__":
    sys.exit(main())
