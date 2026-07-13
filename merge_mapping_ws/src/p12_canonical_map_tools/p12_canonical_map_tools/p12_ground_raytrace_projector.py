import csv
import math
import struct
from pathlib import Path
from typing import Dict, Iterable, List, Optional, Tuple

import numpy as np
import rclpy
from diagnostic_msgs.msg import DiagnosticArray, DiagnosticStatus, KeyValue
from nav_msgs.msg import OccupancyGrid, Odometry
from rclpy.node import Node
from rclpy.qos import DurabilityPolicy, HistoryPolicy, QoSProfile, ReliabilityPolicy
from sensor_msgs.msg import PointCloud2, PointField
from sensor_msgs_py import point_cloud2
from std_msgs.msg import Header


FIELD_FORMATS = {
    1: ("b", 1),
    2: ("B", 1),
    3: ("h", 2),
    4: ("H", 2),
    5: ("i", 4),
    6: ("I", 4),
    7: ("f", 4),
    8: ("d", 8),
}

PC_FIELDS = [
    PointField(name="x", offset=0, datatype=PointField.FLOAT32, count=1),
    PointField(name="y", offset=4, datatype=PointField.FLOAT32, count=1),
    PointField(name="z", offset=8, datatype=PointField.FLOAT32, count=1),
]


def stamp_to_float(stamp) -> float:
    return float(stamp.sec) + float(stamp.nanosec) * 1e-9


def yaw_from_quat(q) -> float:
    siny_cosp = 2.0 * (q.w * q.z + q.x * q.y)
    cosy_cosp = 1.0 - 2.0 * (q.y * q.y + q.z * q.z)
    return math.atan2(siny_cosp, cosy_cosp)


def iter_xyz(msg: PointCloud2) -> Iterable[Tuple[float, float, float]]:
    offsets: Dict[str, Tuple[int, str]] = {}
    endian = ">" if msg.is_bigendian else "<"
    for field in msg.fields:
        if field.name in ("x", "y", "z") and field.datatype in FIELD_FORMATS:
            fmt, _ = FIELD_FORMATS[field.datatype]
            offsets[field.name] = (field.offset, endian + fmt)
    if not all(name in offsets for name in ("x", "y", "z")):
        raise ValueError("PointCloud2 requires x/y/z fields")
    data = bytes(msg.data)
    for row in range(msg.height):
        row_base = row * msg.row_step
        for col in range(msg.width):
            base = row_base + col * msg.point_step
            x = float(struct.unpack_from(offsets["x"][1], data, base + offsets["x"][0])[0])
            y = float(struct.unpack_from(offsets["y"][1], data, base + offsets["y"][0])[0])
            z = float(struct.unpack_from(offsets["z"][1], data, base + offsets["z"][0])[0])
            if math.isfinite(x) and math.isfinite(y) and math.isfinite(z):
                yield x, y, z


class P12GroundRaytraceProjector(Node):
    def __init__(self) -> None:
        super().__init__("p12_ground_raytrace_projector")
        self.cloud_topic = self.declare_parameter("cloud_topic", "/cloud_registered").value
        self.odom_topic = self.declare_parameter("odom_topic", "/ground/odom").value
        self.map_topic = self.declare_parameter("map_topic", "/map").value
        self.debug_map_topic = self.declare_parameter("debug_map_topic", "/p12/map").value
        self.status_topic = self.declare_parameter("status_topic", "/p12/projection_status").value
        self.ground_points_topic = self.declare_parameter("ground_points_topic", "/p12/ground_points").value
        self.obstacle_points_topic = self.declare_parameter("obstacle_points_topic", "/p12/obstacle_points").value
        self.map_frame = self.declare_parameter("map_frame", "map").value
        self.resolution = float(self.declare_parameter("resolution", 0.20).value)
        self.origin_x = float(self.declare_parameter("origin_x", -35.0).value)
        self.origin_y = float(self.declare_parameter("origin_y", -35.0).value)
        self.width_m = float(self.declare_parameter("width_m", 70.0).value)
        self.height_m = float(self.declare_parameter("height_m", 70.0).value)
        self.max_ray_range = float(self.declare_parameter("max_ray_range", 20.0).value)
        self.min_ray_range = float(self.declare_parameter("min_ray_range", 0.55).value)
        self.point_stride = int(self.declare_parameter("point_stride", 4).value)
        self.publish_period_sec = 1.0 / max(float(self.declare_parameter("publish_rate", 1.0).value), 0.1)
        self.height_mode = self.declare_parameter("height_mode", "global").value
        self.ground_z_min = float(self.declare_parameter("ground_z_min", -0.30).value)
        self.ground_z_max = float(self.declare_parameter("ground_z_max", 0.08).value)
        self.obstacle_z_min = float(self.declare_parameter("obstacle_z_min", 0.10).value)
        self.obstacle_z_max = float(self.declare_parameter("obstacle_z_max", 1.80).value)
        self.minimum_observations = int(self.declare_parameter("minimum_observations", 2).value)
        self.hit_increment = int(self.declare_parameter("hit_increment", 2).value)
        self.miss_increment = int(self.declare_parameter("miss_increment", 1).value)
        self.hit_decay_by_miss = int(self.declare_parameter("hit_decay_by_miss", 1).value)
        self.self_filter_radius = float(self.declare_parameter("self_filter_radius", 0.55).value)
        self.footprint_clear_radius = float(self.declare_parameter("footprint_clear_radius", 0.30).value)
        self.max_odom_sync_error = float(self.declare_parameter("max_odom_sync_error", 0.20).value)
        self.metrics_csv_path = self.declare_parameter("metrics_csv", "").value

        self.width = max(1, int(round(self.width_m / self.resolution)))
        self.height = max(1, int(round(self.height_m / self.resolution)))
        self.hit = np.zeros((self.height, self.width), dtype=np.int16)
        self.miss = np.zeros((self.height, self.width), dtype=np.int16)
        self.odom_cache: List[Tuple[float, float, float, float, float]] = []
        self.latest_stamp = None
        self.latest_stamp_sec: Optional[float] = None
        self.last_publish_stamp_sec: Optional[float] = None
        self.last_cloud_stamp_sec: Optional[float] = None
        self.timestamp_reverse_count = 0
        self.cloud_count = 0
        self.raytraced_frame_count = 0
        self.sync_drop_count = 0
        self.sync_errors: List[float] = []
        self.self_filtered_point_count = 0
        self.ground_point_count = 0
        self.obstacle_point_count = 0
        self.ignored_point_count = 0
        self.raytrace_free_update_count = 0
        self.raytrace_hit_update_count = 0
        self.footprint_cleared_cell_count = 0
        self.last_error = ""

        self.metrics_csv = None
        self.metrics_writer = None
        if self.metrics_csv_path:
            Path(self.metrics_csv_path).parent.mkdir(parents=True, exist_ok=True)
            self.metrics_csv = open(self.metrics_csv_path, "w", newline="", encoding="utf-8")
            self.metrics_writer = csv.writer(self.metrics_csv)
            self.metrics_writer.writerow([
                "cloud_count", "stamp_sec", "sync_error_sec", "ground_points", "obstacle_points",
                "ignored_points", "self_filtered_points", "free_updates", "hit_updates",
                "footprint_cleared_cells", "map_publish_count",
            ])

        sub_qos = QoSProfile(
            history=HistoryPolicy.KEEP_LAST,
            depth=80,
            reliability=ReliabilityPolicy.BEST_EFFORT,
            durability=DurabilityPolicy.VOLATILE,
        )
        map_qos = QoSProfile(
            history=HistoryPolicy.KEEP_LAST,
            depth=1,
            reliability=ReliabilityPolicy.RELIABLE,
            durability=DurabilityPolicy.TRANSIENT_LOCAL,
        )
        self.map_pub = self.create_publisher(OccupancyGrid, self.map_topic, map_qos)
        self.debug_map_pub = self.create_publisher(OccupancyGrid, self.debug_map_topic, map_qos)
        self.status_pub = self.create_publisher(DiagnosticArray, self.status_topic, 10)
        self.ground_pub = self.create_publisher(PointCloud2, self.ground_points_topic, 10)
        self.obstacle_pub = self.create_publisher(PointCloud2, self.obstacle_points_topic, 10)
        self.create_subscription(PointCloud2, self.cloud_topic, self.cloud_cb, sub_qos)
        self.create_subscription(Odometry, self.odom_topic, self.odom_cb, 50)
        self.publish_count = 0
        self.get_logger().info(
            f"P12 raytrace projector: cloud={self.cloud_topic}, odom={self.odom_topic}, "
            f"map={self.map_topic}, qos=RELIABLE+TRANSIENT_LOCAL, frame={self.map_frame}, "
            f"bounds=({self.origin_x},{self.origin_y},{self.width_m},{self.height_m}), "
            f"resolution={self.resolution}, height_mode={self.height_mode}"
        )

    def odom_cb(self, msg: Odometry) -> None:
        stamp = stamp_to_float(msg.header.stamp)
        p = msg.pose.pose.position
        yaw = yaw_from_quat(msg.pose.pose.orientation)
        self.odom_cache.append((stamp, float(p.x), float(p.y), float(p.z), yaw))
        if len(self.odom_cache) > 800:
            self.odom_cache = self.odom_cache[-500:]

    def nearest_odom(self, stamp_sec: float) -> Optional[Tuple[float, float, float, float, float]]:
        if not self.odom_cache:
            return None
        return min(self.odom_cache, key=lambda row: abs(row[0] - stamp_sec))

    def cloud_cb(self, msg: PointCloud2) -> None:
        stamp_sec = stamp_to_float(msg.header.stamp)
        if self.last_cloud_stamp_sec is not None and stamp_sec < self.last_cloud_stamp_sec:
            self.timestamp_reverse_count += 1
        self.last_cloud_stamp_sec = stamp_sec
        self.latest_stamp = msg.header.stamp
        self.latest_stamp_sec = stamp_sec
        self.cloud_count += 1
        odom = self.nearest_odom(stamp_sec)
        if odom is None:
            self.sync_drop_count += 1
            self.last_error = "NO_ODOM_FOR_CLOUD"
            return
        sync_error = abs(odom[0] - stamp_sec)
        self.sync_errors.append(sync_error)
        if sync_error > self.max_odom_sync_error:
            self.sync_drop_count += 1
            self.last_error = f"ODOM_SYNC_ERROR_{sync_error:.3f}"
            return
        ox, oy, oz = odom[1], odom[2], odom[3]
        frame_ground = []
        frame_obstacles = []
        frame_ground_count = 0
        frame_obstacle_count = 0
        frame_ignored_count = 0
        frame_self_filtered = 0
        frame_free_updates = 0
        frame_hit_updates = 0
        try:
            for idx, (x, y, z) in enumerate(iter_xyz(msg)):
                if self.point_stride > 1 and idx % self.point_stride:
                    continue
                dx = x - ox
                dy = y - oy
                rng = math.hypot(dx, dy)
                if rng < self.min_ray_range:
                    frame_self_filtered += 1
                    continue
                if rng > self.max_ray_range:
                    frame_ignored_count += 1
                    continue
                height = z - oz if self.height_mode == "relative_odom" else z
                if self.ground_z_min <= height <= self.ground_z_max:
                    endpoint = self.world_to_cell(x, y)
                    if endpoint is not None:
                        frame_free_updates += self.trace_free(ox, oy, x, y, include_endpoint=True)
                        frame_ground_count += 1
                        if len(frame_ground) < 3000:
                            frame_ground.append((x, y, z))
                elif self.obstacle_z_min <= height <= self.obstacle_z_max:
                    endpoint = self.world_to_cell(x, y)
                    if endpoint is not None:
                        frame_free_updates += self.trace_free(ox, oy, x, y, include_endpoint=False)
                        self.add_hit(endpoint[0], endpoint[1])
                        frame_hit_updates += 1
                        frame_obstacle_count += 1
                        if len(frame_obstacles) < 3000:
                            frame_obstacles.append((x, y, z))
                    else:
                        frame_ignored_count += 1
                else:
                    frame_ignored_count += 1
        except Exception as exc:
            self.last_error = str(exc)
            self.get_logger().warn(f"projection failed: {exc}")
            return
        cleared = self.clear_footprint(ox, oy)
        self.raytraced_frame_count += 1
        self.self_filtered_point_count += frame_self_filtered
        self.ground_point_count += frame_ground_count
        self.obstacle_point_count += frame_obstacle_count
        self.ignored_point_count += frame_ignored_count
        self.raytrace_free_update_count += frame_free_updates
        self.raytrace_hit_update_count += frame_hit_updates
        self.footprint_cleared_cell_count += cleared
        self.last_error = ""
        self.write_metrics(stamp_sec, sync_error, frame_ground_count, frame_obstacle_count,
                           frame_ignored_count, frame_self_filtered, frame_free_updates,
                           frame_hit_updates, cleared)
        header = Header()
        header.stamp = msg.header.stamp
        header.frame_id = self.map_frame
        if frame_ground:
            self.ground_pub.publish(point_cloud2.create_cloud(header, PC_FIELDS, frame_ground))
        if frame_obstacles:
            self.obstacle_pub.publish(point_cloud2.create_cloud(header, PC_FIELDS, frame_obstacles))
        if self.last_publish_stamp_sec is None or stamp_sec - self.last_publish_stamp_sec >= self.publish_period_sec:
            self.publish_map(msg.header.stamp)
            self.last_publish_stamp_sec = stamp_sec

    def world_to_cell(self, x: float, y: float) -> Optional[Tuple[int, int]]:
        cx = int(math.floor((x - self.origin_x) / self.resolution))
        cy = int(math.floor((y - self.origin_y) / self.resolution))
        if 0 <= cx < self.width and 0 <= cy < self.height:
            return cx, cy
        return None

    def add_miss(self, cx: int, cy: int) -> None:
        if 0 <= cx < self.width and 0 <= cy < self.height:
            self.miss[cy, cx] = min(32700, self.miss[cy, cx] + self.miss_increment)
            if self.hit_decay_by_miss > 0 and self.hit[cy, cx] > 0:
                self.hit[cy, cx] = max(0, self.hit[cy, cx] - self.hit_decay_by_miss)

    def add_hit(self, cx: int, cy: int) -> None:
        if 0 <= cx < self.width and 0 <= cy < self.height:
            self.hit[cy, cx] = min(32700, self.hit[cy, cx] + self.hit_increment)

    def trace_free(self, ox: float, oy: float, ex: float, ey: float, include_endpoint: bool) -> int:
        start = self.world_to_cell(ox, oy)
        end = self.world_to_cell(ex, ey)
        if start is None or end is None:
            return 0
        cells = self.bresenham(start[0], start[1], end[0], end[1])
        if not include_endpoint and cells:
            cells = cells[:-1]
        updates = 0
        for cx, cy in cells:
            self.add_miss(cx, cy)
            updates += 1
        return updates

    def clear_footprint(self, ox: float, oy: float) -> int:
        center = self.world_to_cell(ox, oy)
        if center is None:
            return 0
        radius_cells = int(math.ceil(self.footprint_clear_radius / self.resolution))
        cleared = 0
        for dy in range(-radius_cells, radius_cells + 1):
            for dx in range(-radius_cells, radius_cells + 1):
                if math.hypot(dx * self.resolution, dy * self.resolution) <= self.footprint_clear_radius:
                    cx = center[0] + dx
                    cy = center[1] + dy
                    if 0 <= cx < self.width and 0 <= cy < self.height:
                        self.hit[cy, cx] = 0
                        self.miss[cy, cx] = max(self.miss[cy, cx], self.minimum_observations)
                        cleared += 1
        return cleared

    @staticmethod
    def bresenham(x0: int, y0: int, x1: int, y1: int) -> List[Tuple[int, int]]:
        points = []
        dx = abs(x1 - x0)
        dy = -abs(y1 - y0)
        sx = 1 if x0 < x1 else -1
        sy = 1 if y0 < y1 else -1
        err = dx + dy
        x, y = x0, y0
        while True:
            points.append((x, y))
            if x == x1 and y == y1:
                break
            e2 = 2 * err
            if e2 >= dy:
                err += dy
                x += sx
            if e2 <= dx:
                err += dx
                y += sy
        return points

    def build_grid(self) -> List[int]:
        observed_free = self.miss >= self.minimum_observations
        observed_occ = self.hit >= self.minimum_observations
        grid = np.full((self.height, self.width), -1, dtype=np.int8)
        grid[observed_free] = 0
        grid[observed_occ] = 100
        return grid.reshape(-1).astype(int).tolist()

    def publish_map(self, stamp) -> None:
        msg = OccupancyGrid()
        msg.header.stamp = stamp
        msg.header.frame_id = self.map_frame
        msg.info.map_load_time = stamp
        msg.info.resolution = self.resolution
        msg.info.width = self.width
        msg.info.height = self.height
        msg.info.origin.position.x = self.origin_x
        msg.info.origin.position.y = self.origin_y
        msg.info.origin.orientation.w = 1.0
        msg.data = self.build_grid()
        self.map_pub.publish(msg)
        self.debug_map_pub.publish(msg)
        self.publish_count += 1
        self.publish_status(msg.header)

    def publish_status(self, header: Header) -> None:
        grid = np.asarray(self.build_grid(), dtype=np.int16)
        total = max(1, grid.size)
        sync_p95 = float(np.percentile(np.asarray(self.sync_errors), 95)) if self.sync_errors else math.nan
        st = DiagnosticStatus()
        st.name = "p12_ground_raytrace_projector"
        st.level = DiagnosticStatus.OK if not self.last_error else DiagnosticStatus.WARN
        st.message = "OK_RAYTRACE_INPUT_HEADER_TIME" if not self.last_error else self.last_error
        values = {
            "cloud_count": self.cloud_count,
            "raytraced_frame_count": self.raytraced_frame_count,
            "sync_drop_count": self.sync_drop_count,
            "sync_error_p95_sec": f"{sync_p95:.6f}" if math.isfinite(sync_p95) else "NO_DATA",
            "self_filtered_point_count": self.self_filtered_point_count,
            "ground_point_count": self.ground_point_count,
            "obstacle_point_count": self.obstacle_point_count,
            "ignored_point_count": self.ignored_point_count,
            "raytrace_free_update_count": self.raytrace_free_update_count,
            "raytrace_hit_update_count": self.raytrace_hit_update_count,
            "footprint_cleared_cell_count": self.footprint_cleared_cell_count,
            "map_publish_count": self.publish_count,
            "unknown_ratio": f"{float(np.count_nonzero(grid == -1)) / total:.6f}",
            "free_ratio": f"{float(np.count_nonzero(grid == 0)) / total:.6f}",
            "occupied_ratio": f"{float(np.count_nonzero(grid == 100)) / total:.6f}",
            "timestamp_reverse_count": self.timestamp_reverse_count,
        }
        st.values = [KeyValue(key=k, value=str(v)) for k, v in values.items()]
        da = DiagnosticArray()
        da.header = header
        da.status = [st]
        self.status_pub.publish(da)

    def write_metrics(self, stamp_sec, sync_error, ground, obstacle, ignored, self_filtered, free_updates, hit_updates, cleared) -> None:
        if not self.metrics_writer:
            return
        self.metrics_writer.writerow([
            self.cloud_count, f"{stamp_sec:.9f}", f"{sync_error:.9f}", ground, obstacle,
            ignored, self_filtered, free_updates, hit_updates, cleared, self.publish_count,
        ])
        self.metrics_csv.flush()

    def destroy_node(self) -> bool:
        if self.latest_stamp is not None:
            self.publish_map(self.latest_stamp)
        if self.metrics_csv:
            self.metrics_csv.flush()
            self.metrics_csv.close()
        return super().destroy_node()


def main(args=None) -> None:
    rclpy.init(args=args)
    node = P12GroundRaytraceProjector()
    try:
        rclpy.spin(node)
    finally:
        node.destroy_node()
        rclpy.shutdown()
