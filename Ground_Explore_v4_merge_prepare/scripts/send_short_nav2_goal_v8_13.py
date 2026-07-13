#!/usr/bin/env python3
import argparse
import json
import math
import os
import re
import sys
import time


def quat_to_yaw(q):
    return math.atan2(2 * (q.w * q.z + q.x * q.y), 1 - 2 * (q.y * q.y + q.z * q.z))


def yaw_to_quat(yaw):
    return math.sin(yaw / 2.0), math.cos(yaw / 2.0)


def write_outputs(args, result):
    with open(args.output_json, "w", encoding="utf-8") as f:
        f.write(json.dumps(result, ensure_ascii=False, sort_keys=True, indent=2) + "\n")
    with open(args.output_md, "w", encoding="utf-8") as f:
        f.write("# Manual Goal V8.13 Summary\n\n")
        for key, value in result.items():
            f.write(f"{key}={value}\n")
    print(json.dumps(result, ensure_ascii=False, sort_keys=True))


def log_has_out_of_bounds(run_dir):
    path = os.path.join(run_dir, "logs", "nav2_launch_v8_13.log")
    if not os.path.exists(path):
        return False
    rx = re.compile(r"Robot is out of bounds|Sensor origin|out of map bounds", re.I)
    try:
        with open(path, encoding="utf-8", errors="ignore") as f:
            return any(rx.search(line) for line in f)
    except Exception:
        return False


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--base-frame", default=os.environ.get("NAV2_BASE_FRAME", "base_link"))
    parser.add_argument("--timeout-sec", type=float, default=float(os.environ.get("V8_13_MANUAL_GOAL_TIMEOUT_SEC", "90")))
    parser.add_argument("--distance", type=float, default=0.35)
    parser.add_argument("--x-min", type=float, default=float(os.environ.get("V8_13_BOUNDS_X_MIN", "0.0")))
    parser.add_argument("--x-max", type=float, default=float(os.environ.get("V8_13_BOUNDS_X_MAX", "4.98")))
    parser.add_argument("--y-min", type=float, default=float(os.environ.get("V8_13_BOUNDS_Y_MIN", "0.0")))
    parser.add_argument("--y-max", type=float, default=float(os.environ.get("V8_13_BOUNDS_Y_MAX", "4.98")))
    parser.add_argument("--output-json", required=True)
    parser.add_argument("--output-md", required=True)
    args = parser.parse_args()
    run_dir = os.environ.get("GROUND_EXPLORE_RUN_DIR", "/home/nuaa/ZHY/Ground_Explore_v4/test-log/latest")
    if os.path.islink(run_dir):
        run_dir = os.path.realpath(run_dir)

    result = {
        "manual_goal_test": "FAIL",
        "manual_goal_pose": "NONE",
        "manual_goal_accepted": "FAIL",
        "nav2_feedback_seen": "FAIL",
        "path_seen": "FAIL",
        "cmd_vel_nonzero_seen": "FAIL",
        "odom_distance_m": 0.0,
        "nav2_result": "UNKNOWN",
        "goal_in_bounds": "FAIL",
        "robot_flip_detected": "NO",
        "failure_class": "UNKNOWN",
    }
    ros_domain_id = os.environ.get("ROS_DOMAIN_ID", "")
    ground_domain_id = os.environ.get("GROUND_EXPLORE_ROS_DOMAIN_ID", "")
    result["ros_domain_id"] = ros_domain_id or "UNKNOWN"
    result["ground_explore_ros_domain_id"] = ground_domain_id or "UNKNOWN"
    result["domain_contract"] = "PASS" if ros_domain_id and ground_domain_id and ros_domain_id == ground_domain_id else "FAIL"
    if result["domain_contract"] != "PASS":
        result["failure_class"] = "DOMAIN_CONTRACT_VIOLATION"
        write_outputs(args, result)
        return 10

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
        write_outputs(args, result)
        return 2

    class GoalNode(Node):
        def __init__(self):
            super().__init__("ground_explore_v8_13_short_goal")
            self.buffer = tf2_ros.Buffer()
            self.listener = tf2_ros.TransformListener(self.buffer, self)
            self.client = ActionClient(self, NavigateToPose, "/navigate_to_pose")
            self.odom_samples = []
            self.path_seen = False
            self.cmd_vel_nonzero = False
            self.feedback_count = 0
            self.create_subscription(Odometry, "/odom", self.on_odom, 10)
            self.create_subscription(Path, "/plan", self.on_path, 10)
            self.create_subscription(Twist, "/cmd_vel", self.on_cmd, 10)

        def on_odom(self, msg):
            self.odom_samples.append(msg)
            q = msg.pose.pose.orientation
            roll = math.atan2(2 * (q.w * q.x + q.y * q.z), 1 - 2 * (q.x * q.x + q.y * q.y))
            pitch = math.asin(max(-1.0, min(1.0, 2 * (q.w * q.y - q.z * q.x))))
            if abs(math.degrees(roll)) > 45 or abs(math.degrees(pitch)) > 45:
                result["robot_flip_detected"] = "YES"

        def on_path(self, msg):
            if len(msg.poses) > 0:
                self.path_seen = True

        def on_cmd(self, msg):
            if abs(msg.linear.x) > 1e-4 or abs(msg.angular.z) > 1e-4:
                self.cmd_vel_nonzero = True

    rclpy.init(args=None)
    node = GoalNode()
    warmup_deadline = time.time() + 8.0
    while time.time() < warmup_deadline:
        rclpy.spin_once(node, timeout_sec=0.1)
    try:
        tf = node.buffer.lookup_transform("map", args.base_frame, Time(), timeout=Duration(seconds=5.0))
        x = float(tf.transform.translation.x)
        y = float(tf.transform.translation.y)
        yaw = quat_to_yaw(tf.transform.rotation)
    except Exception as exc:
        result["failure_class"] = "MANUAL_TF_FAIL"
        result["tf_error"] = str(exc)
        write_outputs(args, result)
        node.destroy_node()
        rclpy.shutdown()
        return 10

    goal_pose = None
    for label, dyaw in [("forward", 0.0), ("left", math.pi / 2), ("right", -math.pi / 2), ("backward", math.pi)]:
        gyaw = yaw + dyaw
        gx = x + args.distance * math.cos(gyaw)
        gy = y + args.distance * math.sin(gyaw)
        if args.x_min <= gx <= args.x_max and args.y_min <= gy <= args.y_max:
            goal_pose = (gx, gy, yaw, label)
            result["goal_in_bounds"] = "PASS"
            break
    if goal_pose is None:
        goal_pose = (x, y, yaw + 0.45, "rotate_only")
        result["goal_in_bounds"] = "PASS" if args.x_min <= x <= args.x_max and args.y_min <= y <= args.y_max else "FAIL"

    gx, gy, gyaw, label = goal_pose
    qz, qw = yaw_to_quat(gyaw)
    result["manual_goal_pose"] = f"{gx:.4f},{gy:.4f},{gyaw:.4f},{label}"

    if result["goal_in_bounds"] != "PASS":
        result["failure_class"] = "MANUAL_COSTMAP_OUT_OF_BOUNDS"
        write_outputs(args, result)
        node.destroy_node()
        rclpy.shutdown()
        return 10
    if not node.client.wait_for_server(timeout_sec=10.0):
        result["failure_class"] = "MANUAL_ACTION_SERVER_MISSING"
        write_outputs(args, result)
        node.destroy_node()
        rclpy.shutdown()
        return 10

    goal = NavigateToPose.Goal()
    goal.pose.header.frame_id = "map"
    goal.pose.header.stamp = node.get_clock().now().to_msg()
    goal.pose.pose.position.x = gx
    goal.pose.pose.position.y = gy
    goal.pose.pose.orientation.z = qz
    goal.pose.pose.orientation.w = qw

    def feedback_cb(_feedback):
        node.feedback_count += 1

    send_future = node.client.send_goal_async(goal, feedback_callback=feedback_cb)
    rclpy.spin_until_future_complete(node, send_future, timeout_sec=10.0)
    handle = send_future.result()
    if handle is None or not handle.accepted:
        result["failure_class"] = "MANUAL_GOAL_REJECTED"
        write_outputs(args, result)
        node.destroy_node()
        rclpy.shutdown()
        return 10
    result["manual_goal_accepted"] = "PASS"
    result_future = handle.get_result_async()
    deadline = time.time() + args.timeout_sec
    initial = node.odom_samples[0] if node.odom_samples else None
    nav2_done = False
    while time.time() < deadline:
        rclpy.spin_once(node, timeout_sec=0.2)
        if node.feedback_count > 0:
            result["nav2_feedback_seen"] = "PASS"
        if node.path_seen:
            result["path_seen"] = "PASS"
        if node.cmd_vel_nonzero:
            result["cmd_vel_nonzero_seen"] = "PASS"
        if result_future.done():
            nav2_done = True
            break

    final = node.odom_samples[-1] if node.odom_samples else None
    if initial is not None and final is not None:
        dx = final.pose.pose.position.x - initial.pose.pose.position.x
        dy = final.pose.pose.position.y - initial.pose.pose.position.y
        result["odom_distance_m"] = round(math.hypot(dx, dy), 4)
    if nav2_done:
        try:
            result["nav2_result"] = str(result_future.result().status)
        except Exception:
            result["nav2_result"] = "UNKNOWN"
    else:
        result["nav2_result"] = "ACTIVE"

    if log_has_out_of_bounds(run_dir):
        result["failure_class"] = "MANUAL_COSTMAP_OUT_OF_BOUNDS"
    elif result["robot_flip_detected"] == "YES":
        result["failure_class"] = "MANUAL_TF_FAIL"
    elif (
        result["manual_goal_accepted"] == "PASS"
        and (result["nav2_feedback_seen"] == "PASS" or result["path_seen"] == "PASS")
        and result["cmd_vel_nonzero_seen"] == "PASS"
        and float(result["odom_distance_m"]) >= 0.10
    ):
        result["manual_goal_test"] = "PASS"
        result["failure_class"] = "NONE"
    elif result["manual_goal_accepted"] == "PASS" and float(result["odom_distance_m"]) >= 0.05:
        result["manual_goal_test"] = "PARTIAL_MOTION_PASS"
        result["failure_class"] = "PARTIAL_MOTION_PASS"
    elif result["path_seen"] != "PASS":
        result["failure_class"] = "MANUAL_NO_PLAN"
    elif result["cmd_vel_nonzero_seen"] != "PASS":
        result["failure_class"] = "MANUAL_NO_CMD_VEL"
    else:
        result["failure_class"] = "MANUAL_ROBOT_NOT_MOVING"

    write_outputs(args, result)
    node.destroy_node()
    rclpy.shutdown()
    return 0 if result["manual_goal_test"] in ["PASS", "PARTIAL_MOTION_PASS"] else 10


if __name__ == "__main__":
    try:
        sys.exit(main())
    except SystemExit:
        raise
    except Exception as exc:
        out_json = "/tmp/manual_goal_v8_13_error.json"
        out_md = "/tmp/manual_goal_v8_13_error.md"
        if "--output-json" in sys.argv:
            out_json = sys.argv[sys.argv.index("--output-json") + 1]
        if "--output-md" in sys.argv:
            out_md = sys.argv[sys.argv.index("--output-md") + 1]

        class Args:
            output_json = out_json
            output_md = out_md

        write_outputs(Args, {"manual_goal_test": "FAIL", "failure_class": f"UNHANDLED_ERROR:{exc}"})
        sys.exit(2)
