#!/usr/bin/env python3
import argparse
from collections import deque
import json
import math
from pathlib import Path
import sys
import time

import numpy as np
import rclpy
from nav2_msgs.action import ComputePathToPose
from nav_msgs.msg import OccupancyGrid
from rclpy.action import ActionClient
from rclpy.node import Node
from rclpy.qos import DurabilityPolicy, QoSProfile, ReliabilityPolicy
from rclpy.utilities import remove_ros_args
from tf2_ros import Buffer, TransformListener


class ComputePathProbe(Node):
    def __init__(self, args):
        super().__init__("p13i_compute_path_probe")
        self.args = args
        self.map_msg = None
        qos = QoSProfile(depth=1, reliability=ReliabilityPolicy.RELIABLE, durability=DurabilityPolicy.TRANSIENT_LOCAL)
        self.create_subscription(OccupancyGrid, args.map_topic, self.map_callback, qos)
        self.tf_buffer = Buffer()
        self.tf_listener = TransformListener(self.tf_buffer, self)
        self.client = ActionClient(self, ComputePathToPose, args.compute_action)

    def map_callback(self, message):
        self.map_msg = message

    def spin_until(self, predicate, timeout):
        deadline = time.monotonic() + timeout
        while rclpy.ok() and time.monotonic() < deadline:
            rclpy.spin_once(self, timeout_sec=0.1)
            if predicate():
                return True
        return False

    def select_goal(self, robot_x, robot_y):
        message = self.map_msg
        grid = np.asarray(message.data, dtype=np.int16).reshape((message.info.height, message.info.width))
        resolution = float(message.info.resolution)
        origin_x = float(message.info.origin.position.x)
        origin_y = float(message.info.origin.position.y)
        start = (math.floor((robot_x - origin_x) / resolution), math.floor((robot_y - origin_y) / resolution))
        if not (0 <= start[0] < message.info.width and 0 <= start[1] < message.info.height) or grid[start[1], start[0]] != 0:
            return None, grid
        queue = deque([start])
        visited = {start}
        candidates = []
        while queue:
            x, y = queue.popleft()
            distance = math.hypot(x - start[0], y - start[1]) * resolution
            if self.args.goal_distance_min <= distance <= self.args.goal_distance_max:
                candidates.append((distance, x, y))
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                nx, ny = x + dx, y + dy
                cell = (nx, ny)
                if 0 <= nx < message.info.width and 0 <= ny < message.info.height and cell not in visited and grid[ny, nx] == 0:
                    visited.add(cell)
                    queue.append(cell)
        if not candidates:
            return None, grid
        _, x, y = max(candidates)
        return (origin_x + (x + 0.5) * resolution, origin_y + (y + 0.5) * resolution), grid

    def run(self):
        result = {
            "compute_probe_action_found": False,
            "compute_probe_goal_free": False,
            "compute_probe_result": "NOT_RUN",
            "compute_probe_path_pose_count": 0,
            "compute_probe_path_length": 0.0,
            "compute_probe_collision_check": "NOT_RUN",
            "compute_probe_counted_as_explore_success": False,
            "notice": "MANUAL_COMPUTE_PROBE_NOT_COUNTED_AS_EXPLORE_SUCCESS",
        }
        if not self.spin_until(lambda: self.map_msg is not None, self.args.timeout):
            result["compute_probe_result"] = "MAP_NOT_READY"
            return result
        try:
            transform = self.tf_buffer.lookup_transform(self.args.global_frame, self.args.robot_frame, rclpy.time.Time())
        except Exception as exc:
            result["compute_probe_result"] = f"TF_NOT_READY:{type(exc).__name__}:{exc}"
            return result
        goal_xy, grid = self.select_goal(transform.transform.translation.x, transform.transform.translation.y)
        if goal_xy is None:
            result["compute_probe_result"] = "NO_CONSERVATIVE_FREE_GOAL"
            return result
        result["compute_probe_goal_free"] = True
        result["compute_probe_action_found"] = self.client.wait_for_server(timeout_sec=self.args.timeout)
        if not result["compute_probe_action_found"]:
            result["compute_probe_result"] = "ACTION_NOT_FOUND"
            return result
        goal = ComputePathToPose.Goal()
        goal.goal.header.frame_id = self.args.global_frame
        goal.goal.header.stamp = self.get_clock().now().to_msg()
        goal.goal.pose.position.x = goal_xy[0]
        goal.goal.pose.position.y = goal_xy[1]
        goal.goal.pose.orientation.w = 1.0
        send_future = self.client.send_goal_async(goal)
        rclpy.spin_until_future_complete(self, send_future, timeout_sec=self.args.timeout)
        handle = send_future.result()
        if handle is None or not handle.accepted:
            result["compute_probe_result"] = "GOAL_REJECTED"
            return result
        result_future = handle.get_result_async()
        rclpy.spin_until_future_complete(self, result_future, timeout_sec=self.args.timeout)
        wrapped = result_future.result()
        if wrapped is None:
            result["compute_probe_result"] = "RESULT_TIMEOUT"
            return result
        path = wrapped.result.path
        result["compute_probe_path_pose_count"] = len(path.poses)
        length = 0.0
        collision = "FREE"
        last = None
        message = self.map_msg
        for pose in path.poses:
            x, y = pose.pose.position.x, pose.pose.position.y
            if last is not None:
                length += math.hypot(x - last[0], y - last[1])
            last = (x, y)
            gx = math.floor((x - message.info.origin.position.x) / message.info.resolution)
            gy = math.floor((y - message.info.origin.position.y) / message.info.resolution)
            if not (0 <= gx < message.info.width and 0 <= gy < message.info.height):
                collision = "OUT_OF_BOUNDS"
                break
            value = int(grid[gy, gx])
            if value < 0:
                collision = "UNKNOWN"
                break
            if value > 50:
                collision = "COLLISION"
                break
        result["compute_probe_path_length"] = length
        result["compute_probe_collision_check"] = collision
        result["compute_probe_result"] = "SUCCESS" if path.poses and collision == "FREE" else "PATH_NOT_SAFE_OR_EMPTY"
        return result


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--map-topic", default="/map")
    parser.add_argument(
        "--compute-action", "--action-name", dest="compute_action",
        default="/p13c/compute_path_to_pose",
    )
    parser.add_argument("--global-frame", default="map")
    parser.add_argument("--robot-frame", default="base_footprint")
    parser.add_argument("--goal-distance-min", type=float, default=2.0)
    parser.add_argument("--goal-distance-max", type=float, default=5.0)
    parser.add_argument("--timeout", type=float, default=15.0)
    parser.add_argument("--output-json", required=True)
    args = parser.parse_args(remove_ros_args(args=sys.argv)[1:])
    rclpy.init(args=sys.argv)
    node = ComputePathProbe(args)
    try:
        result = node.run()
        Path(args.output_json).write_text(json.dumps(result, indent=2, sort_keys=True), encoding="utf-8")
        print(json.dumps(result, indent=2, sort_keys=True))
        raise SystemExit(0 if result["compute_probe_result"] == "SUCCESS" else 2)
    finally:
        node.destroy_node()
        if rclpy.ok():
            rclpy.shutdown()


if __name__ == "__main__":
    main()
