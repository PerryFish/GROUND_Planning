import math
import struct
from typing import Dict, Iterable, List, Optional, Tuple

import rclpy
from diagnostic_msgs.msg import DiagnosticArray, DiagnosticStatus, KeyValue
from nav_msgs.msg import OccupancyGrid, Odometry
from rclpy.node import Node
from sensor_msgs.msg import PointCloud2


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


def field_offsets(msg: PointCloud2) -> Dict[str, Tuple[int, str]]:
    offsets = {}
    endian = ">" if msg.is_bigendian else "<"
    for field in msg.fields:
        if field.name in ("x", "y", "z") and field.datatype in FIELD_FORMATS:
            fmt, _ = FIELD_FORMATS[field.datatype]
            offsets[field.name] = (field.offset, endian + fmt)
    return offsets


def iter_xyz(msg: PointCloud2) -> Iterable[Tuple[float, float, float]]:
    offsets = field_offsets(msg)
    if not all(name in offsets for name in ("x", "y", "z")):
        raise ValueError("PointCloud2 requires x/y/z fields for ground projection")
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


class Ground3DProjection(Node):
    def __init__(self) -> None:
        super().__init__("ground_3d_projection_node")

        self.map_frame = self.declare_parameter("map_frame", "map").value
        self.canonical_map_frame = self.declare_parameter("canonical_map_frame", "bimodal/map").value
        self.resolution = float(self.declare_parameter("resolution", 0.15).value)
        self.width_m = float(self.declare_parameter("width_m", 50.0).value)
        self.height_m = float(self.declare_parameter("height_m", 50.0).value)
        self.origin_x = float(self.declare_parameter("origin_x", -25.0).value)
        self.origin_y = float(self.declare_parameter("origin_y", -25.0).value)
        self.robot_clear_radius = float(self.declare_parameter("robot_clear_radius", 0.45).value)
        self.raycast_max_range = float(self.declare_parameter("raycast_max_range", 12.0).value)
        self.obstacle_z_min = float(self.declare_parameter("obstacle_z_min", 0.08).value)
        self.obstacle_z_max = float(self.declare_parameter("obstacle_z_max", 1.80).value)
        self.free_z_min = float(self.declare_parameter("free_z_min", -0.20).value)
        self.free_z_max = float(self.declare_parameter("free_z_max", 1.20).value)
        self.occupied_value = int(self.declare_parameter("occupied_value", 100).value)
        self.free_value = int(self.declare_parameter("free_value", 0).value)
        self.unknown_value = int(self.declare_parameter("unknown_value", -1).value)
        self.publish_rate_hz = float(self.declare_parameter("publish_rate_hz", 1.0).value)
        self.enable_raycast_clearing = bool(self.declare_parameter("enable_raycast_clearing", True).value)
        self.enable_robot_footprint_clearing = bool(
            self.declare_parameter("enable_robot_footprint_clearing", True).value
        )

        self.width = max(1, int(round(self.width_m / self.resolution)))
        self.height = max(1, int(round(self.height_m / self.resolution)))
        self.grid: List[int] = [self.unknown_value] * (self.width * self.height)
        self.robot_xy: Optional[Tuple[float, float]] = None
        self.local_points_processed = 0
        self.global_points_processed = 0
        self.last_error = ""
        self.last_local_cloud_time = None
        self.last_global_cloud_time = None
        self.last_odom_time = None

        self.map_pub = self.create_publisher(OccupancyGrid, "/map", 1)
        self.ground_map_pub = self.create_publisher(OccupancyGrid, "/ground/map_2d", 1)
        self.status_pub = self.create_publisher(DiagnosticArray, "/ground/projection_status", 10)
        self.create_subscription(PointCloud2, "/bimodal/map_3d/local_registered", self.local_cloud_cb, 10)
        self.create_subscription(PointCloud2, "/bimodal/map_3d/pointcloud", self.global_cloud_cb, 10)
        self.create_subscription(Odometry, "/ground/odom", self.odom_cb, 10)
        self.create_timer(1.0 / max(self.publish_rate_hz, 0.1), self.publish_map)

        self.get_logger().warn(
            "/map is a DERIVED_2D_AUXILIARY_MAP; final delivery map is /bimodal/map_3d/pointcloud"
        )
        self.get_logger().info(
            "ground_3d_projection_node contract: inputs /bimodal/map_3d/local_registered, "
            "/bimodal/map_3d/pointcloud, /ground/odom; outputs /map, /ground/map_2d, "
            f"/ground/projection_status; map_frame={self.map_frame}, canonical_map_frame={self.canonical_map_frame}, "
            f"resolution={self.resolution}, size=({self.width_m}m,{self.height_m}m), origin=({self.origin_x},{self.origin_y})"
        )

    def odom_cb(self, msg: Odometry) -> None:
        self.robot_xy = (msg.pose.pose.position.x, msg.pose.pose.position.y)
        self.last_odom_time = self.get_clock().now()
        if self.enable_robot_footprint_clearing:
            self.clear_robot_footprint()

    def local_cloud_cb(self, msg: PointCloud2) -> None:
        self.last_local_cloud_time = self.get_clock().now()
        try:
            count = 0
            for point in iter_xyz(msg):
                if self.process_local_point(point):
                    count += 1
            self.local_points_processed += count
            self.last_error = ""
        except Exception as exc:  # noqa: BLE001 - projection must stay alive
            self.last_error = str(exc)
            self.get_logger().warn(f"local_registered projection failed: {exc}")

    def global_cloud_cb(self, msg: PointCloud2) -> None:
        self.last_global_cloud_time = self.get_clock().now()
        try:
            count = 0
            for x, y, z in iter_xyz(msg):
                if self.obstacle_z_min <= z <= self.obstacle_z_max:
                    cell = self.world_to_cell(x, y)
                    if cell is not None:
                        self.set_cell(cell[0], cell[1], self.occupied_value)
                        count += 1
            self.global_points_processed += count
            self.last_error = ""
        except Exception as exc:  # noqa: BLE001
            self.last_error = str(exc)
            self.get_logger().warn(f"global pointcloud projection failed: {exc}")

    def process_local_point(self, point: Tuple[float, float, float]) -> bool:
        x, y, z = point
        if not (self.obstacle_z_min <= z <= self.obstacle_z_max):
            return False
        endpoint = self.world_to_cell(x, y)
        if endpoint is None:
            return False
        if self.robot_xy is not None and self.enable_raycast_clearing:
            rx, ry = self.robot_xy
            dist = math.hypot(x - rx, y - ry)
            if dist <= self.raycast_max_range:
                start = self.world_to_cell(rx, ry)
                if start is not None:
                    for cx, cy in self.bresenham(start[0], start[1], endpoint[0], endpoint[1])[:-1]:
                        self.set_cell(cx, cy, self.free_value, preserve_occupied=True)
        self.set_cell(endpoint[0], endpoint[1], self.occupied_value)
        return True

    def clear_robot_footprint(self) -> None:
        if self.robot_xy is None:
            return
        rx, ry = self.robot_xy
        center = self.world_to_cell(rx, ry)
        if center is None:
            return
        radius_cells = int(math.ceil(self.robot_clear_radius / self.resolution))
        for dy in range(-radius_cells, radius_cells + 1):
            for dx in range(-radius_cells, radius_cells + 1):
                if math.hypot(dx * self.resolution, dy * self.resolution) <= self.robot_clear_radius:
                    self.set_cell(center[0] + dx, center[1] + dy, self.free_value)

    def world_to_cell(self, x: float, y: float) -> Optional[Tuple[int, int]]:
        cx = int(math.floor((x - self.origin_x) / self.resolution))
        cy = int(math.floor((y - self.origin_y) / self.resolution))
        if 0 <= cx < self.width and 0 <= cy < self.height:
            return cx, cy
        return None

    def set_cell(self, x: int, y: int, value: int, preserve_occupied: bool = False) -> None:
        if not (0 <= x < self.width and 0 <= y < self.height):
            return
        idx = y * self.width + x
        if preserve_occupied and self.grid[idx] == self.occupied_value:
            return
        self.grid[idx] = value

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

    def publish_map(self) -> None:
        msg = OccupancyGrid()
        msg.header.stamp = self.get_clock().now().to_msg()
        msg.header.frame_id = self.map_frame
        msg.info.map_load_time = msg.header.stamp
        msg.info.resolution = self.resolution
        msg.info.width = self.width
        msg.info.height = self.height
        msg.info.origin.position.x = self.origin_x
        msg.info.origin.position.y = self.origin_y
        msg.info.origin.orientation.w = 1.0
        msg.data = list(self.grid)
        self.map_pub.publish(msg)
        self.ground_map_pub.publish(msg)
        self.publish_status()

    def publish_status(self) -> None:
        status = DiagnosticStatus()
        status.name = "ground_3d_projection_node"
        status.hardware_id = "derived_2d_auxiliary_projection"
        status.level = DiagnosticStatus.OK if not self.last_error else DiagnosticStatus.WARN
        status.message = "DERIVED_2D_AUXILIARY_MAP"
        values = {
            "final_delivery_map": "/bimodal/map_3d/pointcloud",
            "derived_2d_map": "/map",
            "derived_2d_map_is_final_delivery": "NO",
            "map_updates_published": "NO_P1_FULL_MAP_ONLY",
            "robot_pose_available": str(self.robot_xy is not None),
            "local_points_processed": self.local_points_processed,
            "global_points_processed": self.global_points_processed,
            "last_error": self.last_error,
        }
        status.values = [KeyValue(key=k, value=str(v)) for k, v in values.items()]
        array = DiagnosticArray()
        array.header.stamp = self.get_clock().now().to_msg()
        array.status = [status]
        self.status_pub.publish(array)


def main(args=None) -> None:
    rclpy.init(args=args)
    node = Ground3DProjection()
    try:
        rclpy.spin(node)
    finally:
        node.destroy_node()
        rclpy.shutdown()
