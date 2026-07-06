#!/usr/bin/env python3
import argparse
import json
import math
import os
import subprocess
import sys
import time


def yaw_to_quat(yaw):
    return math.sin(yaw / 2.0), math.cos(yaw / 2.0)


def write(args, result):
    with open(args.output_json, "w", encoding="utf-8") as f:
        json.dump(result, f, indent=2, sort_keys=True)
        f.write("\n")
    with open(args.output_md, "w", encoding="utf-8") as f:
        f.write("# Return Home V8.14\n\n")
        for k, v in result.items():
            f.write(f"{k}={v}\n")
    print(json.dumps(result, sort_keys=True))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--run-dir", required=True)
    ap.add_argument("--home-json", required=True)
    ap.add_argument("--base-frame", default=os.environ.get("NAV2_BASE_FRAME", "base_link"))
    ap.add_argument("--timeout-sec", type=float, default=120.0)
    ap.add_argument("--distance-tolerance", type=float, default=0.30)
    ap.add_argument("--output-json", required=True)
    ap.add_argument("--output-md", required=True)
    args = ap.parse_args()
    result = {
        "return_home_attempted": "YES",
        "return_home_goal_accepted": "FAIL",
        "return_home_path_seen": "FAIL",
        "return_home_cmd_vel_seen": "FAIL",
        "return_home_odom_distance_m": 0.0,
        "distance_to_home_start": "UNKNOWN",
        "distance_to_home_end": "UNKNOWN",
        "return_home_result": "FAIL",
        "failure_class": "RETURN_HOME_NOT_REACHED",
    }
    try:
        import rclpy
        from geometry_msgs.msg import Twist
        from nav2_msgs.action import NavigateToPose
        from nav_msgs.msg import Odometry, Path
        from rclpy.action import ActionClient
        from rclpy.duration import Duration
        from rclpy.node import Node
        from rclpy.time import Time
        import tf2_ros
    except Exception as exc:
        result["failure_class"] = f"IMPORT_FAILED:{exc}"
        write(args, result)
        return 2
    home_json = args.home_json
    if not os.path.exists(home_json):
        for name in ("home_pose_v8_13.json", "home_pose_v8_10.json", "home_pose_v8_11.json", "home_pose_v8_12.json"):
            cand = os.path.join(args.run_dir, name)
            if os.path.exists(cand):
                home_json = cand
                break
    try:
        home = json.load(open(home_json, encoding="utf-8"))
        hx, hy, hyaw = float(home["home_x"]), float(home["home_y"]), float(home.get("home_yaw", 0.0))
    except Exception as exc:
        result["return_home_result"] = "SKIP"
        result["failure_class"] = f"HOME_POSE_INVALID:{exc}"
        write(args, result)
        return 10

    class N(Node):
        def __init__(self):
            super().__init__("ground_explore_v8_14_return_home")
            self.odom = []
            self.path_seen = False
            self.cmd_seen = False
            self.buffer = tf2_ros.Buffer()
            self.listener = tf2_ros.TransformListener(self.buffer, self)
            self.client = ActionClient(self, NavigateToPose, "/navigate_to_pose")
            self.create_subscription(Odometry, "/odom", lambda m: self.odom.append(m), 10)
            self.create_subscription(Path, "/plan", lambda m: setattr(self, "path_seen", self.path_seen or bool(m.poses)), 10)
            self.create_subscription(Twist, "/cmd_vel", self.on_cmd, 10)
        def on_cmd(self, msg):
            if abs(msg.linear.x) > 1e-4 or abs(msg.angular.z) > 1e-4:
                self.cmd_seen = True

    rclpy.init(args=None)
    node = N()
    def pose_dist():
        try:
            tf = node.buffer.lookup_transform("map", args.base_frame, Time(), timeout=Duration(seconds=1.0))
            x, y = float(tf.transform.translation.x), float(tf.transform.translation.y)
            return math.hypot(x - hx, y - hy)
        except Exception:
            return None
    warm = time.time() + 5
    while time.time() < warm:
        rclpy.spin_once(node, timeout_sec=0.1)
    d0 = pose_dist()
    if d0 is not None:
        result["distance_to_home_start"] = round(d0, 4)
        if d0 <= args.distance_tolerance:
            result["distance_to_home_end"] = round(d0, 4)
            result["return_home_result"] = "PASS"
            result["failure_class"] = "NONE"
            write(args, result)
            node.destroy_node()
            rclpy.shutdown()
            return 0
    if not node.client.wait_for_server(timeout_sec=10.0):
        result["failure_class"] = "NAV2_ACTION_MISSING"
        write(args, result)
        node.destroy_node()
        rclpy.shutdown()
        return 10
    offsets = [(0, 0), (0.2, 0), (-0.2, 0), (0, 0.2), (0, -0.2)]
    accepted = None
    for ox, oy in offsets:
        goal = NavigateToPose.Goal()
        goal.pose.header.frame_id = "map"
        goal.pose.header.stamp = node.get_clock().now().to_msg()
        goal.pose.pose.position.x = hx + ox
        goal.pose.pose.position.y = hy + oy
        qz, qw = yaw_to_quat(hyaw)
        goal.pose.pose.orientation.z = qz
        goal.pose.pose.orientation.w = qw
        fut = node.client.send_goal_async(goal)
        rclpy.spin_until_future_complete(node, fut, timeout_sec=8.0)
        h = fut.result()
        if h is not None and h.accepted:
            accepted = h
            break
    if accepted is None:
        result["failure_class"] = "RETURN_HOME_GOAL_REJECTED"
        write(args, result)
        node.destroy_node()
        rclpy.shutdown()
        return 10
    result["return_home_goal_accepted"] = "PASS"
    initial = node.odom[0] if node.odom else None
    deadline = time.time() + args.timeout_sec
    clear_done = False
    while time.time() < deadline:
        rclpy.spin_once(node, timeout_sec=0.2)
        if node.path_seen:
            result["return_home_path_seen"] = "PASS"
        if node.cmd_seen:
            result["return_home_cmd_vel_seen"] = "PASS"
        if initial is not None and node.odom:
            dx = node.odom[-1].pose.pose.position.x - initial.pose.pose.position.x
            dy = node.odom[-1].pose.pose.position.y - initial.pose.pose.position.y
            result["return_home_odom_distance_m"] = round(math.hypot(dx, dy), 4)
        d = pose_dist()
        if d is not None:
            result["distance_to_home_end"] = round(d, 4)
            if d <= 0.30:
                result["return_home_result"] = "PASS"
                result["failure_class"] = "NONE"
                break
        if node.path_seen and not node.cmd_seen and not clear_done and time.time() > deadline - args.timeout_sec + 15:
            subprocess.run(["bash", "/home/nuaa/ZHY/Ground_Explore_v4/scripts/clear_nav2_costmaps_v8_10.sh", "--run-dir", args.run_dir, "--reason", "RETURN_HOME_NO_CMD"], timeout=12, check=False)
            clear_done = True
    if result["return_home_result"] != "PASS":
        start = result["distance_to_home_start"]
        end = result["distance_to_home_end"]
        try:
            if float(start) - float(end) >= 0.5 or float(result["return_home_odom_distance_m"]) >= 0.5:
                result["return_home_result"] = "PARTIAL"
                result["failure_class"] = "RETURN_HOME_NOT_REACHED"
            elif result["return_home_path_seen"] != "PASS":
                result["failure_class"] = "RETURN_HOME_NO_PATH"
            elif result["return_home_cmd_vel_seen"] != "PASS":
                result["failure_class"] = "RETURN_HOME_NO_CMD_VEL"
        except Exception:
            pass
    write(args, result)
    node.destroy_node()
    rclpy.shutdown()
    return 0 if result["return_home_result"] in ("PASS", "PARTIAL") else 10


if __name__ == "__main__":
    sys.exit(main())
