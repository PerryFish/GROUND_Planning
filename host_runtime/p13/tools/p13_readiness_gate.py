#!/usr/bin/env python3
import argparse
import json
import math
import time
from pathlib import Path

import numpy as np
import rclpy
from nav_msgs.msg import OccupancyGrid
from rclpy.node import Node
from rclpy.qos import DurabilityPolicy, HistoryPolicy, QoSProfile, ReliabilityPolicy
from tf2_ros import Buffer, TransformListener


class ReadinessGate(Node):
    def __init__(self, args):
        super().__init__("p13_readiness_gate")
        self.args = args
        self.map_msg = None
        self.tf_buffer = Buffer()
        self.tf_listener = TransformListener(self.tf_buffer, self)
        qos = QoSProfile(history=HistoryPolicy.KEEP_LAST, depth=1, reliability=ReliabilityPolicy.RELIABLE, durability=DurabilityPolicy.TRANSIENT_LOCAL)
        self.create_subscription(OccupancyGrid, args.map_topic, self.map_cb, qos)

    def map_cb(self, msg):
        self.map_msg = msg

    def world_to_cell(self, x, y):
        m = self.map_msg
        cx = int(math.floor((x - m.info.origin.position.x) / m.info.resolution))
        cy = int(math.floor((y - m.info.origin.position.y) / m.info.resolution))
        if 0 <= cx < m.info.width and 0 <= cy < m.info.height:
            return cx, cy
        return None

    def footprint_state(self, grid, cx, cy, radius):
        r = int(math.ceil(radius / self.map_msg.info.resolution))
        unknown = False
        for dy in range(-r, r + 1):
            for dx in range(-r, r + 1):
                if math.hypot(dx * self.map_msg.info.resolution, dy * self.map_msg.info.resolution) > radius:
                    continue
                x, y = cx + dx, cy + dy
                if not (0 <= y < grid.shape[0] and 0 <= x < grid.shape[1]):
                    return "OUTSIDE"
                if grid[y, x] > 50:
                    return "OCCUPIED"
                if grid[y, x] < 0:
                    unknown = True
        return "UNKNOWN" if unknown else "FREE"

    def check(self):
        result = {"clock_received": self.get_clock().now().nanoseconds > 0, "map_received": self.map_msg is not None}
        if self.map_msg is None:
            return False, result
        try:
            tf = self.tf_buffer.lookup_transform(self.args.global_frame, self.args.robot_frame, rclpy.time.Time())
            x = tf.transform.translation.x; y = tf.transform.translation.y
            result["dynamic_tf_ready"] = True
            result["robot_x"] = x; result["robot_y"] = y
        except Exception as exc:
            result["dynamic_tf_ready"] = False
            result["tf_error"] = str(exc)
            return False, result
        grid = np.asarray(self.map_msg.data, dtype=np.int16).reshape((self.map_msg.info.height, self.map_msg.info.width))
        cell = self.world_to_cell(x, y)
        if cell is None:
            result["robot_footprint_ready"] = False
            result["robot_footprint_state"] = "OUTSIDE"
            return False, result
        state = self.footprint_state(grid, cell[0], cell[1], self.args.footprint_radius)
        result["robot_footprint_state"] = state
        result["robot_footprint_ready"] = state == "FREE"
        result["unknown_ratio"] = float(np.count_nonzero(grid < 0)) / grid.size
        result["free_ratio"] = float(np.count_nonzero(grid == 0)) / grid.size
        result["occupied_ratio"] = float(np.count_nonzero(grid > 50)) / grid.size
        return state == "FREE", result


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--timeout", type=float, default=180.0)
    p.add_argument("--map-topic", default="/map")
    p.add_argument("--global-frame", default="map")
    p.add_argument("--robot-frame", default="base_link")
    p.add_argument("--footprint-radius", type=float, default=0.30)
    p.add_argument("--output-json", required=True)
    args = p.parse_args()
    rclpy.init()
    node = ReadinessGate(args)
    deadline = time.time() + args.timeout
    last = {}
    ready = False
    while rclpy.ok() and time.time() < deadline:
        rclpy.spin_once(node, timeout_sec=0.2)
        ready, last = node.check()
        if ready:
            break
    last["ready"] = ready
    Path(args.output_json).parent.mkdir(parents=True, exist_ok=True)
    json.dump(last, open(args.output_json, "w"), indent=2, sort_keys=True)
    node.destroy_node(); rclpy.shutdown()
    raise SystemExit(0 if ready else 2)


if __name__ == "__main__":
    main()
