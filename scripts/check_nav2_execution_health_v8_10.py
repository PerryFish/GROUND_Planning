#!/usr/bin/env python3
import argparse
import json
import math
import os
import sys
import time


def write(args, data):
    with open(args.output_json, "w", encoding="utf-8") as f:
        json.dump(data, f, indent=2, sort_keys=True)
        f.write("\n")
    with open(args.output_md, "w", encoding="utf-8") as f:
        f.write("# Nav2 Execution Health V8.10\n\n")
        for k, v in data.items():
            f.write(f"{k}={v}\n")
    print(json.dumps(data, sort_keys=True))


def q_rp(q):
    roll = math.atan2(2*(q.w*q.x + q.y*q.z), 1 - 2*(q.x*q.x + q.y*q.y))
    pitch = math.asin(max(-1.0, min(1.0, 2*(q.w*q.y - q.z*q.x))))
    return math.degrees(roll), math.degrees(pitch)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--run-dir", default=os.environ.get("GROUND_EXPLORE_RUN_DIR", "/home/nuaa/ZHY/Ground_Explore_v4/test-log/latest"))
    ap.add_argument("--base-frame", default=os.environ.get("NAV2_BASE_FRAME", "base_link"))
    ap.add_argument("--output-json", required=True)
    ap.add_argument("--output-md", required=True)
    args = ap.parse_args()
    result = {"nav2_execution_health": "FAIL", "failure_class": "UNKNOWN"}
    try:
        import rclpy
        from nav_msgs.msg import Odometry
        from rclpy.duration import Duration
        from rclpy.node import Node
        from rclpy.time import Time
        import tf2_ros
    except Exception as exc:
        result["failure_class"] = f"IMPORT_FAILED:{exc}"
        write(args, result)
        return 2

    class N(Node):
        def __init__(self):
            super().__init__("ground_explore_v8_10_execution_health")
            self.odom = None
            self.create_subscription(Odometry, "/odom", lambda m: setattr(self, "odom", m), 10)
            self.buffer = tf2_ros.Buffer()
            self.listener = tf2_ros.TransformListener(self.buffer, self)

    rclpy.init(args=None)
    node = N()
    end = time.time() + 4
    while time.time() < end:
        rclpy.spin_once(node, timeout_sec=0.1)
    nodes = {n for n, _ in node.get_node_names_and_namespaces()}
    topics = {n for n, _ in node.get_topic_names_and_types()}
    result.update({
        "controller_server_active": "PASS" if "/controller_server" in nodes or "controller_server" in {x.strip("/") for x in nodes} else "FAIL",
        "planner_server_active": "PASS" if "/planner_server" in nodes or "planner_server" in {x.strip("/") for x in nodes} else "FAIL",
        "bt_navigator_active": "PASS" if "/bt_navigator" in nodes or "bt_navigator" in {x.strip("/") for x in nodes} else "FAIL",
        "cmd_vel_topic": "PASS" if "/cmd_vel" in topics else "FAIL",
        "plan_topic": "PASS" if "/plan" in topics else "FAIL",
        "global_costmap_topic": "PASS" if "/global_costmap/costmap" in topics else "FAIL",
        "local_costmap_topic": "PASS" if "/local_costmap/costmap" in topics else "FAIL",
    })
    for parent, key in [("map", "map_base_tf"), ("odom", "odom_base_tf")]:
        try:
            node.buffer.lookup_transform(parent, args.base_frame, Time(), timeout=Duration(seconds=0.5))
            result[key] = "PASS"
        except Exception:
            result[key] = "FAIL"
    if node.odom is not None:
        roll, pitch = q_rp(node.odom.pose.pose.orientation)
        result["robot_roll_deg"] = round(roll, 3)
        result["robot_pitch_deg"] = round(pitch, 3)
        result["robot_flip_detected"] = "YES" if abs(roll) > 45 or abs(pitch) > 45 else "NO"
    else:
        result["robot_flip_detected"] = "UNKNOWN"
    log = os.path.join(args.run_dir, "logs", "nav2_launch_v8_10.log")
    txt = open(log, encoding="utf-8", errors="ignore").read() if os.path.exists(log) else ""
    result["costmap_out_of_bounds_count"] = txt.lower().count("out of bounds") + txt.lower().count("sensor origin")
    result["tf_error_count"] = txt.lower().count("timed out waiting for transform") + txt.lower().count("invalid frame")
    ok = all(result.get(k) == "PASS" for k in ["cmd_vel_topic", "plan_topic", "map_base_tf", "odom_base_tf"])
    result["nav2_execution_health"] = "PASS" if ok and result.get("robot_flip_detected") != "YES" else "FAIL"
    result["failure_class"] = "NONE" if result["nav2_execution_health"] == "PASS" else "NAV2_EXECUTION_HEALTH_FAIL"
    node.destroy_node()
    rclpy.shutdown()
    write(args, result)
    return 0 if result["nav2_execution_health"] == "PASS" else 10


if __name__ == "__main__":
    sys.exit(main())
