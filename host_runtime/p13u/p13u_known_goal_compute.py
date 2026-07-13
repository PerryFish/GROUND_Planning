#!/usr/bin/env python3
import argparse
import json
import math
from pathlib import Path
import time

import rclpy
from nav2_msgs.action import ComputePathToPose
from nav_msgs.msg import OccupancyGrid
from rclpy.action import ActionClient
from rclpy.node import Node
from rclpy.qos import DurabilityPolicy, QoSProfile, ReliabilityPolicy
from tf2_ros import Buffer, TransformListener


class KnownGoalProbe(Node):
    def __init__(self, args):
        super().__init__("p13u_known_goal_compute")
        self.args = args
        self.map = None
        qos = QoSProfile(depth=1, reliability=ReliabilityPolicy.RELIABLE, durability=DurabilityPolicy.TRANSIENT_LOCAL)
        self.create_subscription(OccupancyGrid, "/map", self.map_cb, qos)
        self.tf_buffer = Buffer()
        self.tf_listener = TransformListener(self.tf_buffer, self)
        self.client = ActionClient(self, ComputePathToPose, args.compute_action)

    def map_cb(self, message):
        self.map = message

    def wait(self, predicate, timeout):
        deadline = time.monotonic() + timeout
        while rclpy.ok() and time.monotonic() < deadline:
            rclpy.spin_once(self, timeout_sec=0.1)
            if predicate():
                return True
        return False

    def cell_state(self, x, y):
        if self.map is None:
            return "NO_MAP"
        info = self.map.info
        cx = math.floor((x - info.origin.position.x) / info.resolution)
        cy = math.floor((y - info.origin.position.y) / info.resolution)
        if not (0 <= cx < info.width and 0 <= cy < info.height):
            return "OUT_OF_BOUNDS"
        value = int(self.map.data[cy * info.width + cx])
        return "UNKNOWN" if value < 0 else ("LETHAL" if value >= 99 else "FREE")

    def run(self):
        result = {
            "goal_accepted": False, "result_received": False, "planner_success": False,
            "action_status": -1, "error_code": -1, "error_message": "",
            "path_pose_count": 0, "path_length": 0.0, "path_frame": "",
            "planner_elapsed_wall_sec": 0.0,
            "counted_as_explore_success": False,
            "notice": "MANUAL_COMPUTE_PROBE_NOT_COUNTED_AS_EXPLORE_SUCCESS",
        }
        if not self.wait(lambda: self.map is not None, self.args.timeout):
            result["error_message"] = "MAP_NOT_READY"
            return result
        try:
            transform = self.tf_buffer.lookup_transform("map", "base_footprint", rclpy.time.Time())
        except Exception as exc:
            result["error_message"] = f"TF_NOT_READY:{type(exc).__name__}:{exc}"
            return result
        start_x = float(transform.transform.translation.x)
        start_y = float(transform.transform.translation.y)
        result.update(
            start_x=start_x, start_y=start_y,
            start_cell_state=self.cell_state(start_x, start_y),
            goal_cell_state=self.cell_state(self.args.goal_x, self.args.goal_y),
        )
        if not self.client.wait_for_server(timeout_sec=self.args.timeout):
            result["error_message"] = "ACTION_NOT_READY"
            return result
        goal = ComputePathToPose.Goal()
        now = self.get_clock().now().to_msg()
        goal.start.header.frame_id = "map"
        goal.start.header.stamp = now
        goal.start.pose.position.x = start_x
        goal.start.pose.position.y = start_y
        goal.start.pose.orientation.w = 1.0
        goal.goal.header.frame_id = "map"
        goal.goal.header.stamp = now
        goal.goal.pose.position.x = self.args.goal_x
        goal.goal.pose.position.y = self.args.goal_y
        goal.goal.pose.orientation.w = 1.0
        goal.use_start = True
        started = time.monotonic()
        send = self.client.send_goal_async(goal)
        if not self.wait(send.done, self.args.timeout):
            result["error_message"] = "GOAL_RESPONSE_TIMEOUT"
            return result
        handle = send.result()
        result["goal_accepted"] = bool(handle and handle.accepted)
        if not result["goal_accepted"]:
            result["error_message"] = "GOAL_REJECTED"
            return result
        future = handle.get_result_async()
        if not self.wait(future.done, self.args.timeout):
            result["error_message"] = "RESULT_TIMEOUT"
            return result
        wrapped = future.result()
        result["planner_elapsed_wall_sec"] = time.monotonic() - started
        result["result_received"] = wrapped is not None
        if wrapped is None:
            result["error_message"] = "EMPTY_RESULT"
            return result
        result["action_status"] = int(wrapped.status)
        action_result = wrapped.result
        result["error_code"] = int(getattr(action_result, "error_code", 0))
        result["error_message"] = str(getattr(action_result, "error_msg", ""))
        path = action_result.path
        result["path_pose_count"] = len(path.poses)
        result["path_frame"] = path.header.frame_id
        result["path_length"] = sum(
            math.hypot(b.pose.position.x - a.pose.position.x, b.pose.position.y - a.pose.position.y)
            for a, b in zip(path.poses, path.poses[1:])
        )
        result["planner_success"] = (
            result["action_status"] == 4 and result["error_code"] == 0
            and result["path_pose_count"] > 1 and result["path_length"] > 0 and result["path_frame"] == "map"
        )
        return result


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--compute-action", default="/p13c/compute_path_to_pose")
    parser.add_argument("--goal-x", type=float, default=-3.4999996230006225)
    parser.add_argument("--goal-y", type=float, default=9.700000573694705)
    parser.add_argument("--timeout", type=float, default=30.0)
    parser.add_argument("--output-json", required=True)
    args = parser.parse_args()
    rclpy.init()
    node = KnownGoalProbe(args)
    try:
        result = node.run()
        Path(args.output_json).write_text(json.dumps(result, indent=2, sort_keys=True), encoding="utf-8")
        print(json.dumps(result, indent=2, sort_keys=True))
        raise SystemExit(0 if result["planner_success"] else 77)
    finally:
        node.destroy_node()
        if rclpy.ok():
            rclpy.shutdown()


if __name__ == "__main__":
    main()
