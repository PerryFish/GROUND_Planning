#!/usr/bin/env python3
import json
import math
import os
import sys
import time
from collections import deque

import rclpy
from geometry_msgs.msg import PoseStamped
from nav2_msgs.action import ComputePathToPose
from nav_msgs.msg import OccupancyGrid, Odometry, Path
from rclpy.action import ActionClient
from rclpy.node import Node


ROOT = "/home/nuaa/ZHY/Ground_Explore_v4_merge_Mapping"
LOG_DIR = f"{ROOT}/merge_mapping_analysis/p4_nav2_shadow/logs"
P3_GOAL_LOG = f"{ROOT}/merge_mapping_analysis/p3_ground_explore_readonly/logs/nav2_shadow_goals.jsonl"


def yaw_to_quat(yaw):
    return (0.0, 0.0, math.sin(yaw * 0.5), math.cos(yaw * 0.5))


def load_goal_from_p3(path):
    if not os.path.exists(path):
        return None
    with open(path, "r", encoding="utf-8") as handle:
        for line in handle:
            if not line.strip():
                continue
            data = json.loads(line)
            if data.get("goal_in_map") == "YES" and data.get("goal_on_occupied_cell") == "NO":
                return float(data["x"]), float(data["y"]), "P3_CAPTURED_GOAL"
    return None


class ComputePathClient(Node):
    def __init__(self):
        super().__init__("compute_path_to_pose_client_node")
        self.declare_parameter("action_name", "/compute_path_to_pose")
        self.declare_parameter("goal_x", -1.6435888409614563)
        self.declare_parameter("goal_y", -0.028204161387223464)
        self.declare_parameter("goal_yaw", 0.0)
        self.declare_parameter("goal_frame", "map")
        self.declare_parameter("goal_log_path", P3_GOAL_LOG)
        self.declare_parameter("status_file", f"{LOG_DIR}/compute_path_status.env")
        self.declare_parameter("path_json_file", f"{LOG_DIR}/compute_path_result.json")
        self.declare_parameter("timeout_sec", 20.0)
        self.declare_parameter("use_explicit_start", True)
        self.map_msg = None
        self.odom_msg = None
        self.create_subscription(OccupancyGrid, "/map", self._map_cb, 10)
        self.create_subscription(Odometry, "/odom", self._odom_cb, 10)
        self.path_pub = self.create_publisher(Path, "/p4/nav2_shadow/computed_path", 10)
        self.client = ActionClient(self, ComputePathToPose, self.get_parameter("action_name").value)

    def _map_cb(self, msg):
        self.map_msg = msg

    def _odom_cb(self, msg):
        self.odom_msg = msg

    def wait_for_map_odom(self, timeout):
        end = time.monotonic() + timeout
        while rclpy.ok() and time.monotonic() < end and (self.map_msg is None or self.odom_msg is None):
            rclpy.spin_once(self, timeout_sec=0.1)
        return self.map_msg is not None and self.odom_msg is not None

    def choose_goal(self):
        loaded = load_goal_from_p3(self.get_parameter("goal_log_path").value)
        if loaded:
            return loaded
        return (
            float(self.get_parameter("goal_x").value),
            float(self.get_parameter("goal_y").value),
            "CONFIG_DEFAULT_GOAL",
        )

    def world_to_cell(self, x, y):
        if self.map_msg is None:
            return None
        info = self.map_msg.info
        res = float(info.resolution)
        if res <= 0.0:
            return None
        mx = int(math.floor((x - info.origin.position.x) / res))
        my = int(math.floor((y - info.origin.position.y) / res))
        if not (0 <= mx < info.width and 0 <= my < info.height):
            return None
        return mx, my

    def cell_to_world(self, mx, my):
        info = self.map_msg.info
        res = float(info.resolution)
        return (
            info.origin.position.x + (mx + 0.5) * res,
            info.origin.position.y + (my + 0.5) * res,
        )

    def cell_data_value(self, mx, my):
        info = self.map_msg.info
        if not (0 <= mx < info.width and 0 <= my < info.height):
            return None
        return int(self.map_msg.data[my * info.width + mx])

    def find_nearest_free_cell(self, start):
        info = self.map_msg.info
        sx, sy = start
        if self.cell_data_value(sx, sy) == 0:
            return sx, sy
        queue = deque([(sx, sy)])
        seen = {(sx, sy)}
        while queue:
            x, y = queue.popleft()
            if self.cell_data_value(x, y) == 0:
                return x, y
            for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                if 0 <= nx < info.width and 0 <= ny < info.height and (nx, ny) not in seen:
                    seen.add((nx, ny))
                    queue.append((nx, ny))
        return None

    def current_free_start_world(self):
        if self.map_msg is None or self.odom_msg is None:
            return None
        px = float(self.odom_msg.pose.pose.position.x)
        py = float(self.odom_msg.pose.pose.position.y)
        start = self.world_to_cell(px, py)
        if start is None:
            return None
        start = self.find_nearest_free_cell(start)
        if start is None:
            return None
        return self.cell_to_world(*start), start

    def choose_auto_goal_from_current_map(self):
        start_data = self.current_free_start_world()
        if start_data is None:
            return None
        (px, py), start = start_data

        info = self.map_msg.info
        queue = deque([start])
        seen = {start}
        best = start
        best_score = -1.0
        while queue:
            x, y = queue.popleft()
            wx, wy = self.cell_to_world(x, y)
            dist = math.hypot(wx - px, wy - py)
            # Prefer a nearby reachable goal for planner-only API validation.
            # Wider exploration goals are still generated by explore_lite in P3.
            if 0.25 <= dist <= 0.75 and dist > best_score:
                best = (x, y)
                best_score = dist
            for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                if not (0 <= nx < info.width and 0 <= ny < info.height):
                    continue
                if (nx, ny) in seen:
                    continue
                # Planner-only validation uses a conservative free-space target.
                # Unknown cells remain valid exploration space but are less useful
                # for proving that Nav2 can plan on the derived map.
                if self.cell_data_value(nx, ny) != 0:
                    continue
                seen.add((nx, ny))
                queue.append((nx, ny))

        if best_score < 0.0:
            for x, y in seen:
                wx, wy = self.cell_to_world(x, y)
                dist = math.hypot(wx - px, wy - py)
                if dist > best_score:
                    best = (x, y)
                    best_score = dist

        gx, gy = self.cell_to_world(*best)
        if best_score < 0.2:
            return None
        return gx, gy, "AUTO_SELECTED_FROM_DERIVED_MAP"

    def cell_value(self, x, y):
        if self.map_msg is None:
            return None, False
        cell = self.world_to_cell(x, y)
        if cell is None:
            return None, False
        return self.cell_data_value(*cell), True

    def path_crosses_occupied(self, path):
        if self.map_msg is None:
            return "UNKNOWN"
        for pose in path.poses:
            value, in_map = self.cell_value(pose.pose.position.x, pose.pose.position.y)
            if in_map and value is not None and value >= 100:
                return "YES"
        return "NO"

    def write_status(self, values):
        os.makedirs(LOG_DIR, exist_ok=True)
        with open(self.get_parameter("status_file").value, "w", encoding="utf-8") as handle:
            for key, value in values.items():
                handle.write(f"{key}={value}\n")
        with open(self.get_parameter("path_json_file").value, "w", encoding="utf-8") as handle:
            json.dump(values, handle, indent=2, sort_keys=True)

    def send_goal_and_wait(self, gx, gy, source, timeout):
        value, in_map = self.cell_value(gx, gy)
        goal = ComputePathToPose.Goal()
        goal.goal.header.frame_id = self.get_parameter("goal_frame").value
        goal.goal.header.stamp = self.get_clock().now().to_msg()
        goal.goal.pose.position.x = gx
        goal.goal.pose.position.y = gy
        goal.goal.pose.position.z = 0.0
        qx, qy, qz, qw = yaw_to_quat(float(self.get_parameter("goal_yaw").value))
        goal.goal.pose.orientation.x = qx
        goal.goal.pose.orientation.y = qy
        goal.goal.pose.orientation.z = qz
        goal.goal.pose.orientation.w = qw
        start_world = self.current_free_start_world()
        if bool(self.get_parameter("use_explicit_start").value) and start_world is not None:
            (sx, sy), _ = start_world
            goal.start.header.frame_id = self.get_parameter("goal_frame").value
            goal.start.header.stamp = goal.goal.header.stamp
            goal.start.pose.position.x = sx
            goal.start.pose.position.y = sy
            goal.start.pose.position.z = 0.0
            goal.start.pose.orientation.w = 1.0
            goal.use_start = True
        else:
            sx = "TF_CURRENT"
            sy = "TF_CURRENT"
            goal.use_start = False
        goal.planner_id = "GridBased"
        send_future = self.client.send_goal_async(goal)
        rclpy.spin_until_future_complete(self, send_future, timeout_sec=timeout)
        goal_handle = send_future.result()
        if goal_handle is None or not goal_handle.accepted:
            return {
                "source": source,
                "goal_x": gx,
                "goal_y": gy,
                "goal_in_map": "YES" if in_map else "NO",
                "goal_on_occupied_cell": "YES" if value is not None and value >= 100 else "NO",
                "start_x": sx,
                "start_y": sy,
                "use_start": "YES" if goal.use_start else "NO",
                "accepted": "NO",
                "result_received": "FAIL",
                "path": None,
            }
        result_future = goal_handle.get_result_async()
        rclpy.spin_until_future_complete(self, result_future, timeout_sec=timeout)
        wrapped = result_future.result()
        if wrapped is None:
            return {
                "source": source,
                "goal_x": gx,
                "goal_y": gy,
                "goal_in_map": "YES" if in_map else "NO",
                "goal_on_occupied_cell": "YES" if value is not None and value >= 100 else "NO",
                "start_x": sx,
                "start_y": sy,
                "use_start": "YES" if goal.use_start else "NO",
                "accepted": "YES",
                "result_received": "PARTIAL",
                "path": None,
            }
        return {
            "source": source,
            "goal_x": gx,
            "goal_y": gy,
            "goal_in_map": "YES" if in_map else "NO",
            "goal_on_occupied_cell": "YES" if value is not None and value >= 100 else "NO",
            "start_x": sx,
            "start_y": sy,
            "use_start": "YES" if goal.use_start else "NO",
            "accepted": "YES",
            "result_received": "PASS",
            "path": wrapped.result.path,
        }

    def run(self):
        status = {
            "compute_path_action_available": "FAIL",
            "compute_path_goal_sent": "FAIL",
            "compute_path_result_received": "FAIL",
            "path_generated": "FAIL",
            "path_pose_count": 0,
            "path_frame": "UNKNOWN",
            "path_crosses_occupied_cell": "UNKNOWN",
            "goal_source": "UNKNOWN",
            "goal_x": "UNKNOWN",
            "goal_y": "UNKNOWN",
            "goal_in_map": "UNKNOWN",
            "goal_on_occupied_cell": "UNKNOWN",
            "goal_attempts": 0,
            "use_start": "UNKNOWN",
            "start_x": "UNKNOWN",
            "start_y": "UNKNOWN",
        }
        timeout = float(self.get_parameter("timeout_sec").value)
        self.wait_for_map_odom(8.0)
        if not self.client.wait_for_server(timeout_sec=timeout):
            self.write_status(status)
            return 2
        status["compute_path_action_available"] = "PASS"

        candidates = [self.choose_goal()]
        auto_goal = self.choose_auto_goal_from_current_map()
        if auto_goal and auto_goal[:2] != candidates[0][:2]:
            candidates.append(auto_goal)

        path = None
        attempts = []
        for gx, gy, source in candidates:
            status["compute_path_goal_sent"] = "PASS"
            attempt = self.send_goal_and_wait(gx, gy, source, timeout)
            attempts.append({k: v for k, v in attempt.items() if k != "path"})
            status["goal_attempts"] = len(attempts)
            status["goal_source"] = source
            status["goal_x"] = gx
            status["goal_y"] = gy
            status["goal_in_map"] = attempt["goal_in_map"]
            status["goal_on_occupied_cell"] = attempt["goal_on_occupied_cell"]
            status["use_start"] = attempt["use_start"]
            status["start_x"] = attempt["start_x"]
            status["start_y"] = attempt["start_y"]
            status["compute_path_result_received"] = attempt["result_received"]
            path = attempt["path"]
            if path is not None and path.poses:
                break

        status["goal_attempt_details_json"] = json.dumps(attempts, sort_keys=True)
        if path is None:
            self.write_status(status)
            return 4
        status["compute_path_result_received"] = "PASS"
        status["path_pose_count"] = len(path.poses)
        status["path_frame"] = path.header.frame_id or "UNKNOWN"
        if path.poses:
            status["path_generated"] = "PASS"
            self.path_pub.publish(path)
        status["path_crosses_occupied_cell"] = self.path_crosses_occupied(path)
        self.write_status(status)
        return 0 if path.poses else 5


def main():
    rclpy.init()
    node = ComputePathClient()
    try:
        rc = node.run()
    finally:
        node.destroy_node()
        rclpy.shutdown()
    sys.exit(rc)


if __name__ == "__main__":
    main()
