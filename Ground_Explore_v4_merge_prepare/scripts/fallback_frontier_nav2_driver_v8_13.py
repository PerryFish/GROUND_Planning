#!/usr/bin/env python3
import argparse
import csv
import json
import math
import os
import sys
import time


def yaw_to_quat(yaw):
    return math.sin(yaw / 2.0), math.cos(yaw / 2.0)


def write_outputs(args, result, rows):
    with open(args.output_json, "w", encoding="utf-8") as f:
        json.dump(result, f, indent=2, sort_keys=True)
        f.write("\n")
    with open(args.output_md, "w", encoding="utf-8") as f:
        f.write("# Fallback Frontier Driver V8.13\n\n")
        for k, v in result.items():
            f.write(f"{k}={v}\n")
    with open(args.output_csv, "w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(["event_time", "event", "x", "y", "detail"])
        w.writerows(rows)
    print(json.dumps(result, sort_keys=True))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--run-dir", required=True)
    ap.add_argument("--base-frame", default=os.environ.get("NAV2_BASE_FRAME", "base_link"))
    ap.add_argument("--timeout-sec", type=float, default=90.0)
    ap.add_argument("--output-json", required=True)
    ap.add_argument("--output-md", required=True)
    ap.add_argument("--output-csv", required=True)
    args = ap.parse_args()
    rows = []
    result = {
        "fallback_used": "YES",
        "frontier_cluster_count": 0,
        "selected_goal": "NONE",
        "goal_accepted": "FAIL",
        "path_seen": "FAIL",
        "cmd_vel_seen": "FAIL",
        "odom_distance": 0.0,
        "result": "FAIL",
        "failure_class": "FALLBACK_FRONTIER_FAILED",
    }
    try:
        import rclpy
        from geometry_msgs.msg import Twist
        from nav2_msgs.action import NavigateToPose
        from nav_msgs.msg import OccupancyGrid, Odometry, Path
        from rclpy.action import ActionClient
        from rclpy.duration import Duration
        from rclpy.node import Node
        from rclpy.time import Time
        import tf2_ros
    except Exception as exc:
        result["failure_class"] = f"IMPORT_FAILED:{exc}"
        write_outputs(args, result, rows)
        return 2

    class N(Node):
        def __init__(self):
            super().__init__("ground_explore_v8_13_fallback_frontier")
            self.map = None
            self.odom = []
            self.path_seen = False
            self.cmd_seen = False
            self.create_subscription(OccupancyGrid, "/map", lambda m: setattr(self, "map", m), 10)
            self.create_subscription(Odometry, "/odom", self.on_odom, 10)
            self.create_subscription(Path, "/plan", lambda m: setattr(self, "path_seen", self.path_seen or bool(m.poses)), 10)
            self.create_subscription(Twist, "/cmd_vel", self.on_cmd, 10)
            self.client = ActionClient(self, NavigateToPose, "/navigate_to_pose")
            self.buffer = tf2_ros.Buffer()
            self.listener = tf2_ros.TransformListener(self.buffer, self)

        def on_odom(self, msg):
            self.odom.append(msg)

        def on_cmd(self, msg):
            if abs(msg.linear.x) > 1e-4 or abs(msg.angular.z) > 1e-4:
                self.cmd_seen = True

    rclpy.init(args=None)
    node = N()
    end = time.time() + min(12.0, args.timeout_sec / 3.0)
    while time.time() < end and node.map is None:
        rclpy.spin_once(node, timeout_sec=0.1)
    if node.map is None:
        result["failure_class"] = "EXPLORE_NO_FRONTIER"
        write_outputs(args, result, rows)
        node.destroy_node()
        rclpy.shutdown()
        return 10
    try:
        tf = node.buffer.lookup_transform("map", args.base_frame, Time(), timeout=Duration(seconds=2.0))
        rx, ry = float(tf.transform.translation.x), float(tf.transform.translation.y)
    except Exception:
        rx, ry = 0.6, 0.6

    msg = node.map
    w, h = msg.info.width, msg.info.height
    res = msg.info.resolution
    ox, oy = msg.info.origin.position.x, msg.info.origin.position.y
    data = msg.data
    candidates = []
    for y in range(1, h - 1, 2):
        for x in range(1, w - 1, 2):
            i = y * w + x
            if data[i] != 0:
                continue
            neigh = [data[(y + dy) * w + (x + dx)] for dx, dy in [(1, 0), (-1, 0), (0, 1), (0, -1)]]
            if -1 in neigh:
                wx, wy = ox + (x + 0.5) * res, oy + (y + 0.5) * res
                d = math.hypot(wx - rx, wy - ry)
                if 0.4 <= d <= 3.0:
                    candidates.append((d, wx, wy))
    candidates.sort(key=lambda t: t[0])
    result["frontier_cluster_count"] = len(candidates)
    if not candidates:
        result["failure_class"] = "EXPLORE_NO_FRONTIER"
        write_outputs(args, result, rows)
        node.destroy_node()
        rclpy.shutdown()
        return 10
    _d, gx, gy = candidates[0]
    yaw = math.atan2(gy - ry, gx - rx)
    result["selected_goal"] = f"{gx:.3f},{gy:.3f},{yaw:.3f}"
    rows.append([time.time(), "selected_goal", gx, gy, result["selected_goal"]])
    if not node.client.wait_for_server(timeout_sec=10.0):
        result["failure_class"] = "NAV2_ACTION_MISSING"
        write_outputs(args, result, rows)
        node.destroy_node()
        rclpy.shutdown()
        return 10
    goal = NavigateToPose.Goal()
    goal.pose.header.frame_id = "map"
    goal.pose.header.stamp = node.get_clock().now().to_msg()
    goal.pose.pose.position.x = gx
    goal.pose.pose.position.y = gy
    qz, qw = yaw_to_quat(yaw)
    goal.pose.pose.orientation.z = qz
    goal.pose.pose.orientation.w = qw
    fut = node.client.send_goal_async(goal)
    rclpy.spin_until_future_complete(node, fut, timeout_sec=10.0)
    handle = fut.result()
    if handle is None or not handle.accepted:
        result["failure_class"] = "EXPLORE_GOAL_REJECTED"
        write_outputs(args, result, rows)
        node.destroy_node()
        rclpy.shutdown()
        return 10
    result["goal_accepted"] = "PASS"
    initial = node.odom[0] if node.odom else None
    deadline = time.time() + args.timeout_sec
    while time.time() < deadline:
        rclpy.spin_once(node, timeout_sec=0.2)
        if node.path_seen:
            result["path_seen"] = "PASS"
        if node.cmd_seen:
            result["cmd_vel_seen"] = "PASS"
        if initial is not None and node.odom:
            dx = node.odom[-1].pose.pose.position.x - initial.pose.pose.position.x
            dy = node.odom[-1].pose.pose.position.y - initial.pose.pose.position.y
            result["odom_distance"] = round(math.hypot(dx, dy), 4)
            if result["odom_distance"] >= 0.2:
                break
    if result["path_seen"] == "PASS" and result["cmd_vel_seen"] == "PASS" and float(result["odom_distance"]) >= 0.2:
        result["result"] = "PASS"
        result["failure_class"] = "NONE"
    elif result["path_seen"] == "PASS" and result["cmd_vel_seen"] == "PASS" and float(result["odom_distance"]) >= 0.1:
        result["result"] = "PARTIAL"
        result["failure_class"] = "NONE"
    elif result["path_seen"] != "PASS":
        result["failure_class"] = "NAV2_NO_PLAN"
    elif result["cmd_vel_seen"] != "PASS":
        result["failure_class"] = "PATH_BUT_NO_CMD_VEL"
    else:
        result["failure_class"] = "CMD_VEL_BUT_NO_ODOM_MOTION"
    write_outputs(args, result, rows)
    node.destroy_node()
    rclpy.shutdown()
    return 0 if result["result"] in ("PASS", "PARTIAL") else 10


if __name__ == "__main__":
    sys.exit(main())
