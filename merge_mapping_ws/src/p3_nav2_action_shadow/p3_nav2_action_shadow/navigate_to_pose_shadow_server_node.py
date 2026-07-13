#!/usr/bin/env python3
import json
import math
import os
import time

import rclpy
from diagnostic_msgs.msg import DiagnosticArray, DiagnosticStatus, KeyValue
from geometry_msgs.msg import PoseStamped
from nav2_msgs.action import NavigateToPose
from nav_msgs.msg import OccupancyGrid, Odometry
from rclpy.action import ActionServer, GoalResponse, CancelResponse
from rclpy.callback_groups import ReentrantCallbackGroup
from rclpy.duration import Duration
from rclpy.node import Node
from rclpy.qos import DurabilityPolicy, HistoryPolicy, QoSProfile, ReliabilityPolicy
from std_msgs.msg import Int32


class NavigateToPoseShadowServer(Node):
    def __init__(self):
        super().__init__("navigate_to_pose_shadow_server_node")
        self.declare_parameter("action_name", "/navigate_to_pose")
        self.declare_parameter("map_topic", "/map")
        self.declare_parameter("odom_topic", "/odom")
        self.declare_parameter("goal_log_topic", "/p3/nav2_shadow/goal")
        self.declare_parameter("goal_status_topic", "/p3/nav2_shadow/status")
        self.declare_parameter("goal_count_topic", "/p3/nav2_shadow/goal_count")
        self.declare_parameter("goal_log_file", "/home/nuaa/ZHY/Ground_Explore_v4_merge_Mapping/merge_mapping_analysis/p3_ground_explore_readonly/logs/nav2_shadow_goals.jsonl")
        self.declare_parameter("hold_active_sec", 2.0)
        self.declare_parameter("auto_succeed", True)
        self.declare_parameter("reject_occupied_goal", True)
        self.declare_parameter("reject_out_of_map_goal", True)

        self.action_name = self.get_parameter("action_name").value
        self.goal_log_file = self.get_parameter("goal_log_file").value
        self.hold_active_sec = float(self.get_parameter("hold_active_sec").value)
        self.auto_succeed = bool(self.get_parameter("auto_succeed").value)
        self.reject_occupied_goal = bool(self.get_parameter("reject_occupied_goal").value)
        self.reject_out_of_map_goal = bool(self.get_parameter("reject_out_of_map_goal").value)

        os.makedirs(os.path.dirname(self.goal_log_file), exist_ok=True)
        qos_latched = QoSProfile(
            history=HistoryPolicy.KEEP_LAST,
            depth=10,
            reliability=ReliabilityPolicy.RELIABLE,
            durability=DurabilityPolicy.TRANSIENT_LOCAL,
        )
        self.goal_pub = self.create_publisher(PoseStamped, self.get_parameter("goal_log_topic").value, qos_latched)
        self.status_pub = self.create_publisher(DiagnosticArray, self.get_parameter("goal_status_topic").value, qos_latched)
        self.count_pub = self.create_publisher(Int32, self.get_parameter("goal_count_topic").value, qos_latched)

        self.map_msg = None
        self.odom_msg = None
        self.goal_count = 0
        self.last_goal_record = None
        self.callback_group = ReentrantCallbackGroup()
        self.create_subscription(OccupancyGrid, self.get_parameter("map_topic").value, self._map_cb, 10)
        self.create_subscription(Odometry, self.get_parameter("odom_topic").value, self._odom_cb, 10)
        self.action_server = ActionServer(
            self,
            NavigateToPose,
            self.action_name,
            execute_callback=self._execute_cb,
            goal_callback=self._goal_cb,
            cancel_callback=self._cancel_cb,
            callback_group=self.callback_group,
        )
        self.get_logger().info(
            "P3 NavigateToPose shadow server active: "
            f"action={self.action_name} "
            f"map={self.get_parameter('map_topic').value} "
            f"odom={self.get_parameter('odom_topic').value} "
            "no_cmd_vel_publish=YES"
        )

    def _map_cb(self, msg):
        self.map_msg = msg

    def _odom_cb(self, msg):
        self.odom_msg = msg

    def _goal_cb(self, goal_request):
        check = self._check_goal(goal_request.pose)
        if check["reject"]:
            self._publish_status("WARN", check)
            self._write_goal(goal_request.pose, check, accepted=False)
            self.get_logger().warning("Rejecting shadow goal: %s", check["reason"])
            return GoalResponse.REJECT
        return GoalResponse.ACCEPT

    def _cancel_cb(self, _goal_handle):
        return CancelResponse.ACCEPT

    def _execute_cb(self, goal_handle):
        goal = goal_handle.request.pose
        check = self._check_goal(goal)
        self.goal_count += 1
        self.goal_pub.publish(goal)
        count = Int32()
        count.data = self.goal_count
        self.count_pub.publish(count)
        self._publish_status("OK" if not check["reject"] else "WARN", check)
        self._write_goal(goal, check, accepted=True)

        feedback = NavigateToPose.Feedback()
        feedback.current_pose = goal
        feedback.navigation_time = Duration(seconds=0.0).to_msg()
        goal_handle.publish_feedback(feedback)

        end_time = time.monotonic() + self.hold_active_sec
        while time.monotonic() < end_time and rclpy.ok():
            time.sleep(0.05)
        result = NavigateToPose.Result()
        if self.auto_succeed:
            goal_handle.succeed()
        else:
            goal_handle.abort()
        return result

    def _check_goal(self, goal):
        frame = goal.header.frame_id
        x = float(goal.pose.position.x)
        y = float(goal.pose.position.y)
        record = {
            "frame_id": frame,
            "x": x,
            "y": y,
            "goal_in_map": "UNKNOWN",
            "goal_on_occupied_cell": "UNKNOWN",
            "cell_value": None,
            "reject": False,
            "reason": "ok",
        }
        if frame != "map":
            record["reject"] = True
            record["reason"] = "goal_frame_not_map"
        if not math.isfinite(x) or not math.isfinite(y):
            record["reject"] = True
            record["reason"] = "goal_coordinate_not_finite"
        if self.map_msg is None:
            record["reason"] = "map_not_received_yet"
            return record
        info = self.map_msg.info
        res = float(info.resolution)
        ox = float(info.origin.position.x)
        oy = float(info.origin.position.y)
        mx = int(math.floor((x - ox) / res)) if res > 0 else -1
        my = int(math.floor((y - oy) / res)) if res > 0 else -1
        in_map = 0 <= mx < info.width and 0 <= my < info.height
        record["goal_in_map"] = "YES" if in_map else "NO"
        if not in_map:
            if self.reject_out_of_map_goal:
                record["reject"] = True
                record["reason"] = "goal_out_of_map"
            return record
        idx = my * info.width + mx
        value = int(self.map_msg.data[idx]) if idx < len(self.map_msg.data) else -999
        record["cell_value"] = value
        occupied = value >= 100
        record["goal_on_occupied_cell"] = "YES" if occupied else "NO"
        if occupied and self.reject_occupied_goal:
            record["reject"] = True
            record["reason"] = "goal_on_occupied_cell"
        return record

    def _publish_status(self, level_name, record):
        array = DiagnosticArray()
        array.header.stamp = self.get_clock().now().to_msg()
        status = DiagnosticStatus()
        status.name = "p3_nav2_action_shadow"
        status.hardware_id = "readonly_shadow"
        status.level = DiagnosticStatus.OK if level_name == "OK" else DiagnosticStatus.WARN
        status.message = record.get("reason", "ok")
        status.values = [
            KeyValue(key="goal_count", value=str(self.goal_count)),
            KeyValue(key="frame_id", value=str(record.get("frame_id", ""))),
            KeyValue(key="goal_in_map", value=str(record.get("goal_in_map", "UNKNOWN"))),
            KeyValue(key="goal_on_occupied_cell", value=str(record.get("goal_on_occupied_cell", "UNKNOWN"))),
            KeyValue(key="cell_value", value=str(record.get("cell_value", "NONE"))),
        ]
        array.status.append(status)
        self.status_pub.publish(array)

    def _write_goal(self, goal, check, accepted):
        record = dict(check)
        record["accepted"] = bool(accepted)
        record["goal_count"] = self.goal_count
        record["stamp_sec"] = int(goal.header.stamp.sec)
        record["stamp_nanosec"] = int(goal.header.stamp.nanosec)
        self.last_goal_record = record
        with open(self.goal_log_file, "a", encoding="utf-8") as handle:
            handle.write(json.dumps(record, sort_keys=True) + "\n")


def main():
    rclpy.init()
    node = NavigateToPoseShadowServer()
    try:
        rclpy.spin(node)
    finally:
        node.destroy_node()
        rclpy.shutdown()


if __name__ == "__main__":
    main()
