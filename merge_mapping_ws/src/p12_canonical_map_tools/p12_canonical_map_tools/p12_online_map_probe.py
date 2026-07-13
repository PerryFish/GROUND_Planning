import csv
import json
import math
from collections import deque
from pathlib import Path
from typing import List, Optional, Tuple

import numpy as np
import rclpy
from nav_msgs.msg import OccupancyGrid, Odometry
from rclpy.node import Node
from rclpy.qos import DurabilityPolicy, HistoryPolicy, QoSProfile, ReliabilityPolicy


def stamp_to_float(stamp) -> float:
    return float(stamp.sec) + float(stamp.nanosec) * 1e-9


class P12OnlineMapProbe(Node):
    def __init__(self) -> None:
        super().__init__("p12_online_map_probe")
        self.map_topic = self.declare_parameter("map_topic", "/map").value
        self.odom_topic = self.declare_parameter("odom_topic", "/ground/odom").value
        self.footprint_radius = float(self.declare_parameter("footprint_radius", 0.30).value)
        self.metrics_json = self.declare_parameter("metrics_json", "").value
        self.pairs_csv = self.declare_parameter("pairs_csv", "").value
        self.local_window_csv = self.declare_parameter("local_window_csv", "").value

        self.odom_cache = deque(maxlen=2000)
        self.map_count = 0
        self.map_stamp_reverse_count = 0
        self.last_map_stamp = None
        self.pair_rows = []
        self.latest_metrics = {}

        qos = QoSProfile(
            history=HistoryPolicy.KEEP_LAST,
            depth=1,
            reliability=ReliabilityPolicy.RELIABLE,
            durability=DurabilityPolicy.TRANSIENT_LOCAL,
        )
        self.create_subscription(OccupancyGrid, self.map_topic, self.map_cb, qos)
        self.create_subscription(Odometry, self.odom_topic, self.odom_cb, 50)
        self.get_logger().info(f"P12 map probe: map={self.map_topic}, odom={self.odom_topic}")

    def odom_cb(self, msg: Odometry) -> None:
        s = stamp_to_float(msg.header.stamp)
        p = msg.pose.pose.position
        self.odom_cache.append((s, float(p.x), float(p.y), float(p.z)))

    def map_cb(self, msg: OccupancyGrid) -> None:
        stamp = stamp_to_float(msg.header.stamp)
        if self.last_map_stamp is not None and stamp < self.last_map_stamp:
            self.map_stamp_reverse_count += 1
        self.last_map_stamp = stamp
        self.map_count += 1
        odom = self.nearest_not_later_odom(stamp)
        if odom is None:
            return
        dt = stamp - odom[0]
        metrics = self.analyze(msg, odom)
        metrics.update({
            "map_count": self.map_count,
            "map_stamp_sec": stamp,
            "odom_stamp_sec": odom[0],
            "map_odom_time_error_sec": dt,
            "map_stamp_reverse_count": self.map_stamp_reverse_count,
        })
        self.latest_metrics = metrics
        self.pair_rows.append([
            self.map_count, f"{stamp:.9f}", f"{odom[0]:.9f}", f"{dt:.9f}",
            metrics.get("robot_x"), metrics.get("robot_y"), metrics.get("center_cell_state"),
            metrics.get("footprint_0p30_state"), metrics.get("configuration_free_component_cells"),
            metrics.get("configuration_free_component_area_m2"),
        ])

    def nearest_not_later_odom(self, stamp: float) -> Optional[Tuple[float, float, float, float]]:
        candidates = [row for row in self.odom_cache if row[0] <= stamp]
        if not candidates:
            return None
        return max(candidates, key=lambda row: row[0])

    def world_to_cell(self, msg: OccupancyGrid, x: float, y: float) -> Optional[Tuple[int, int]]:
        res = float(msg.info.resolution)
        ox = float(msg.info.origin.position.x)
        oy = float(msg.info.origin.position.y)
        cx = int(math.floor((x - ox) / res))
        cy = int(math.floor((y - oy) / res))
        if 0 <= cx < msg.info.width and 0 <= cy < msg.info.height:
            return cx, cy
        return None

    def analyze(self, msg: OccupancyGrid, odom: Tuple[float, float, float, float]) -> dict:
        grid = np.asarray(msg.data, dtype=np.int16).reshape((msg.info.height, msg.info.width))
        total = max(1, grid.size)
        x, y = odom[1], odom[2]
        center = self.world_to_cell(msg, x, y)
        result = {
            "robot_x": x,
            "robot_y": y,
            "resolution_m": float(msg.info.resolution),
            "map_width": int(msg.info.width),
            "map_height": int(msg.info.height),
            "unknown_ratio": float(np.count_nonzero(grid == -1)) / total,
            "free_ratio": float(np.count_nonzero(grid == 0)) / total,
            "occupied_ratio": float(np.count_nonzero(grid > 50)) / total,
            "center_cell_state": "OUTSIDE_MAP",
            "footprint_0p30_state": "OUTSIDE_MAP",
            "nearest_obstacle_distance_m": math.inf,
            "nearest_unknown_distance_m": math.inf,
            "nearest_valid_footprint_pose_distance_m": math.inf,
            "configuration_free_component_cells": 0,
            "configuration_free_component_area_m2": 0.0,
            "configuration_free_component_diameter_m": 0.0,
            "configuration_valid_goal_candidates": 0,
            "frontier_cell_count": 0,
        }
        if center is None:
            return result
        cx, cy = center
        result["center_cell_state"] = self.cell_state(grid[cy, cx])
        for label, radius in [("0p15", 0.15), ("0p20", 0.20), ("0p25", 0.25), ("0p30", 0.30), ("0p35", 0.35)]:
            result[f"footprint_{label}_state"] = self.footprint_state(grid, cx, cy, radius, msg.info.resolution)
        occ_dist, unk_dist = self.nearest_distances(grid, cx, cy, msg.info.resolution)
        result["nearest_obstacle_distance_m"] = occ_dist
        result["nearest_unknown_distance_m"] = unk_dist
        cspace = self.configuration_space(grid, self.footprint_radius, msg.info.resolution)
        if cspace[cy, cx]:
            comp = self.component(cspace, cx, cy)
            ys, xs = np.where(comp)
            cells = int(np.count_nonzero(comp))
            result["configuration_free_component_cells"] = cells
            result["configuration_free_component_area_m2"] = cells * msg.info.resolution * msg.info.resolution
            if cells > 1:
                result["configuration_free_component_diameter_m"] = float(
                    math.hypot(xs.max() - xs.min(), ys.max() - ys.min()) * msg.info.resolution
                )
            result["configuration_valid_goal_candidates"] = int(np.count_nonzero(comp))
        else:
            nearest = self.nearest_valid_pose_distance(cspace, cx, cy, msg.info.resolution)
            result["nearest_valid_footprint_pose_distance_m"] = nearest
        result["frontier_cell_count"] = self.frontier_count(grid)
        return result

    @staticmethod
    def cell_state(value: int) -> str:
        if value < 0:
            return "UNKNOWN"
        if value > 50:
            return "OCCUPIED"
        return "FREE"

    @staticmethod
    def footprint_state(grid, cx: int, cy: int, radius: float, res: float) -> str:
        r = int(math.ceil(radius / res))
        unknown = False
        for dy in range(-r, r + 1):
            for dx in range(-r, r + 1):
                if math.hypot(dx * res, dy * res) > radius:
                    continue
                x = cx + dx
                y = cy + dy
                if not (0 <= y < grid.shape[0] and 0 <= x < grid.shape[1]):
                    return "OUTSIDE_MAP"
                if grid[y, x] > 50:
                    return "OCCUPIED"
                if grid[y, x] < 0:
                    unknown = True
        return "UNKNOWN" if unknown else "FREE"

    @staticmethod
    def configuration_space(grid, radius: float, res: float):
        blocked = grid != 0
        r = int(math.ceil(radius / res))
        inflated = blocked.copy()
        ys, xs = np.where(blocked)
        for y, x in zip(ys, xs):
            y0 = max(0, y - r)
            y1 = min(grid.shape[0], y + r + 1)
            x0 = max(0, x - r)
            x1 = min(grid.shape[1], x + r + 1)
            for yy in range(y0, y1):
                for xx in range(x0, x1):
                    if math.hypot((xx - x) * res, (yy - y) * res) <= radius:
                        inflated[yy, xx] = True
        return ~inflated

    @staticmethod
    def component(mask, sx: int, sy: int):
        comp = np.zeros_like(mask, dtype=bool)
        stack = [(sx, sy)]
        comp[sy, sx] = True
        while stack:
            x, y = stack.pop()
            for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                if 0 <= ny < mask.shape[0] and 0 <= nx < mask.shape[1] and mask[ny, nx] and not comp[ny, nx]:
                    comp[ny, nx] = True
                    stack.append((nx, ny))
        return comp

    @staticmethod
    def nearest_distances(grid, cx: int, cy: int, res: float):
        yy, xx = np.indices(grid.shape)
        dist = np.hypot((xx - cx) * res, (yy - cy) * res)
        occ = dist[grid > 50]
        unk = dist[grid < 0]
        return (float(occ.min()) if occ.size else math.inf, float(unk.min()) if unk.size else math.inf)

    @staticmethod
    def nearest_valid_pose_distance(mask, cx: int, cy: int, res: float) -> float:
        ys, xs = np.where(mask)
        if xs.size == 0:
            return math.inf
        return float(np.hypot((xs - cx) * res, (ys - cy) * res).min())

    @staticmethod
    def frontier_count(grid) -> int:
        count = 0
        h, w = grid.shape
        for y in range(1, h - 1):
            for x in range(1, w - 1):
                if grid[y, x] != 0:
                    continue
                if np.any(grid[y - 1:y + 2, x - 1:x + 2] < 0):
                    count += 1
        return count

    def destroy_node(self) -> bool:
        if self.metrics_json:
            Path(self.metrics_json).parent.mkdir(parents=True, exist_ok=True)
            with open(self.metrics_json, "w", encoding="utf-8") as f:
                json.dump(self.latest_metrics, f, indent=2, sort_keys=True)
        if self.pairs_csv:
            Path(self.pairs_csv).parent.mkdir(parents=True, exist_ok=True)
            with open(self.pairs_csv, "w", newline="", encoding="utf-8") as f:
                writer = csv.writer(f)
                writer.writerow([
                    "map_index", "map_stamp_sec", "odom_stamp_sec", "map_minus_odom_sec",
                    "robot_x", "robot_y", "center_cell_state", "footprint_0p30_state",
                    "configuration_free_component_cells", "configuration_free_component_area_m2",
                ])
                writer.writerows(self.pair_rows)
        return super().destroy_node()


def main(args=None) -> None:
    rclpy.init(args=args)
    node = P12OnlineMapProbe()
    try:
        rclpy.spin(node)
    finally:
        node.destroy_node()
        rclpy.shutdown()
