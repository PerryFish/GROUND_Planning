#!/usr/bin/env python3
import argparse
import json
import math
import os
import sys
import time


def quat_to_yaw(q):
    return math.atan2(2 * (q.w * q.z + q.x * q.y), 1 - 2 * (q.y * q.y + q.z * q.z))


def yaw_to_quat(yaw):
    return math.sin(yaw / 2.0), math.cos(yaw / 2.0)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--base-frame", default=os.environ.get("NAV2_BASE_FRAME", "base_link"))
    parser.add_argument("--timeout-sec", type=float, default=float(os.environ.get("V8_2_MANUAL_GOAL_TIMEOUT_SEC", "90")))
    parser.add_argument("--distance", type=float, default=0.35)
    parser.add_argument("--x-min", type=float, default=float(os.environ.get("V8_2_BOUNDS_X_MIN", "0.0")))
    parser.add_argument("--x-max", type=float, default=float(os.environ.get("V8_2_BOUNDS_X_MAX", "4.98")))
    parser.add_argument("--y-min", type=float, default=float(os.environ.get("V8_2_BOUNDS_Y_MIN", "0.0")))
    parser.add_argument("--y-max", type=float, default=float(os.environ.get("V8_2_BOUNDS_Y_MAX", "4.98")))
    parser.add_argument("--output-json", required=True)
    parser.add_argument("--output-md", required=True)
    args = parser.parse_args()

    result = {
        "manual_goal_test": "FAIL",
        "manual_goal_pose": "NONE",
        "manual_goal_accepted": "FAIL",
        "nav2_feedback_seen": "FAIL",
        "path_seen": "FAIL",
        "cmd_vel_nonzero_seen": "FAIL",
        "odom_distance_m": 0.0,
        "nav2_result": "UNKNOWN",
        "failure_class": "UNKNOWN",
    }

    try:
        import rclpy
        from rclpy.node import Node
        from rclpy.action import ActionClient
        from rclpy.duration import Duration
        from rclpy.time import Time
        from nav2_msgs.action import NavigateToPose
        from nav_msgs.msg import Odometry, Path
        from geometry_msgs.msg import Twist
        import tf2_ros
    except Exception as exc:
        result["failure_class"] = "IMPORT_FAILED:%s" % exc
        write_outputs(args, result)
        return 2

    class GoalNode(Node):
        def __init__(self):
            super().__init__("ground_explore_v8_2_short_goal")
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

        def on_path(self, msg):
            if len(msg.poses) > 0:
                self.path_seen = True

        def on_cmd(self, msg):
            if abs(msg.linear.x) > 1e-4 or abs(msg.angular.z) > 1e-4:
                self.cmd_vel_nonzero = True

    rclpy.init(args=None)
    node = GoalNode()
    start_wait = time.time() + 8.0
    while time.time() < start_wait:
        rclpy.spin_once(node, timeout_sec=0.1)
    try:
        tf = node.buffer.lookup_transform("map", args.base_frame, Time(), timeout=Duration(seconds=5.0))
        x = float(tf.transform.translation.x)
        y = float(tf.transform.translation.y)
        yaw = quat_to_yaw(tf.transform.rotation)
    except Exception as exc:
        result["failure_class"] = "MAP_BASE_TF_UNAVAILABLE:%s" % exc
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
            break
    if goal_pose is None:
        goal_pose = (x, y, yaw + 0.45, "rotate_only")
    gx, gy, gyaw, label = goal_pose
    qz, qw = yaw_to_quat(gyaw)
    result["manual_goal_pose"] = "%.4f,%.4f,%.4f,%s" % (gx, gy, gyaw, label)

    if not node.client.wait_for_server(timeout_sec=10.0):
        result["failure_class"] = "NAVIGATE_TO_POSE_ACTION_MISSING"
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
        result["failure_class"] = "GOAL_REJECTED"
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
        result["odom_distance_m"] = math.hypot(dx, dy)
    if nav2_done:
        try:
            status = result_future.result().status
            result["nav2_result"] = str(status)
        except Exception:
            result["nav2_result"] = "UNKNOWN"
    else:
        result["nav2_result"] = "ACTIVE" if result["manual_goal_accepted"] == "PASS" else "TIMEOUT"
    if result["manual_goal_accepted"] == "PASS" and (result["nav2_feedback_seen"] == "PASS" or result["path_seen"] == "PASS") and result["cmd_vel_nonzero_seen"] == "PASS" and result["odom_distance_m"] >= 0.10:
        result["manual_goal_test"] = "PASS"
        result["failure_class"] = "NONE"
    elif result["manual_goal_accepted"] == "PASS" and result["odom_distance_m"] >= 0.05:
        result["manual_goal_test"] = "PARTIAL"
        result["failure_class"] = "PARTIAL_MOTION_PASS"
    else:
        result["failure_class"] = "ROBOT_NOT_MOVING"
    write_outputs(args, result)
    node.destroy_node()
    rclpy.shutdown()
    return 0 if result["manual_goal_test"] in ["PASS", "PARTIAL"] else 10


def write_outputs(args, result):
    with open(args.output_json, "w", encoding="utf-8") as f:
        f.write(json.dumps(result, ensure_ascii=False, sort_keys=True, indent=2) + "\n")
    with open(args.output_md, "w", encoding="utf-8") as f:
        f.write("# Manual Goal V8.2 Summary\n\n")
        for k, v in result.items():
            f.write(f"{k}={v}\n")
    print(json.dumps(result, ensure_ascii=False, sort_keys=True))


if __name__ == "__main__":
    try:
        sys.exit(main())
    except SystemExit:
        raise
    except Exception as exc:
        out_json = "/tmp/manual_goal_v8_2_error.json"
        out_md = "/tmp/manual_goal_v8_2_error.md"
        if "--output-json" in sys.argv:
            out_json = sys.argv[sys.argv.index("--output-json") + 1]
        if "--output-md" in sys.argv:
            out_md = sys.argv[sys.argv.index("--output-md") + 1]
        class Args:
            output_json = out_json
            output_md = out_md
        write_outputs(Args, {"manual_goal_test": "FAIL", "failure_class": "UNHANDLED_ERROR:%s" % exc})
        sys.exit(2)
