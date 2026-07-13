import math
import os
import struct
import time
from typing import Dict, Iterable, List, Tuple

import rclpy
from diagnostic_msgs.msg import DiagnosticArray, DiagnosticStatus, KeyValue
from geometry_msgs.msg import PoseStamped
from nav_msgs.msg import Odometry, Path
from rclpy.node import Node
from sensor_msgs.msg import PointCloud2
from std_msgs.msg import Float32MultiArray, Int32MultiArray
from std_srvs.srv import Trigger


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


def clone_cloud_with_frame(msg: PointCloud2, frame_id: str) -> PointCloud2:
    out = PointCloud2()
    out.header = msg.header
    out.header.frame_id = frame_id
    out.height = msg.height
    out.width = msg.width
    out.fields = msg.fields
    out.is_bigendian = msg.is_bigendian
    out.point_step = msg.point_step
    out.row_step = msg.row_step
    out.data = msg.data
    out.is_dense = msg.is_dense
    return out


def point_field_offsets(msg: PointCloud2) -> Dict[str, Tuple[int, str]]:
    offsets = {}
    endian = ">" if msg.is_bigendian else "<"
    for field in msg.fields:
        if field.name in ("x", "y", "z") and field.datatype in FIELD_FORMATS:
            fmt, _ = FIELD_FORMATS[field.datatype]
            offsets[field.name] = (field.offset, endian + fmt)
    return offsets


def iter_xyz(msg: PointCloud2) -> Iterable[Tuple[float, float, float]]:
    offsets = point_field_offsets(msg)
    missing = [name for name in ("x", "y", "z") if name not in offsets]
    if missing:
        raise ValueError(f"PointCloud2 missing fields: {','.join(missing)}")
    data = bytes(msg.data)
    for row in range(msg.height):
        row_base = row * msg.row_step
        for col in range(msg.width):
            base = row_base + col * msg.point_step
            try:
                x = float(struct.unpack_from(offsets["x"][1], data, base + offsets["x"][0])[0])
                y = float(struct.unpack_from(offsets["y"][1], data, base + offsets["y"][0])[0])
                z = float(struct.unpack_from(offsets["z"][1], data, base + offsets["z"][0])[0])
            except struct.error as exc:
                raise ValueError(f"PointCloud2 data parse failed at point {row}:{col}: {exc}") from exc
            if math.isfinite(x) and math.isfinite(y) and math.isfinite(z):
                yield x, y, z


class Map3DAdapter(Node):
    def __init__(self) -> None:
        super().__init__("map3d_adapter_node")

        self.native_local_cloud_topic = self.declare_parameter("native_local_cloud_topic", "/cloud_registered").value
        self.native_global_cloud_topic = self.declare_parameter("native_global_cloud_topic", "/Laser_map").value
        self.native_odom_topic = self.declare_parameter("native_odom_topic", "/aft_mapped_to_init").value
        self.native_path_topic = self.declare_parameter("native_path_topic", "/path").value
        self.native_map_status_topic = self.declare_parameter("native_map_status_topic", "/map_status").value
        self.native_esdf_topic = self.declare_parameter("native_esdf_topic", "/planning/esdf_map").value
        self.native_frame = self.declare_parameter("native_frame", "camera_init").value
        self.canonical_map_frame = self.declare_parameter("canonical_map_frame", "bimodal/map").value
        self.assume_native_frame_equals_canonical = bool(
            self.declare_parameter("assume_native_frame_equals_canonical", True).value
        )
        self.enable_local_cloud_global_fallback = bool(
            self.declare_parameter("enable_local_cloud_global_fallback", True).value
        )
        self.save_dir = self.declare_parameter(
            "save_dir",
            "/home/nuaa/ZHY/Ground_Explore_v4_merge_Mapping/merge_mapping_runtime/maps",
        ).value

        self.local_pub = self.create_publisher(PointCloud2, "/bimodal/map_3d/local_registered", 10)
        self.pointcloud_pub = self.create_publisher(PointCloud2, "/bimodal/map_3d/pointcloud", 10)
        self.occupied_pub = self.create_publisher(PointCloud2, "/bimodal/map_3d/occupied", 10)
        self.status_pub = self.create_publisher(DiagnosticArray, "/bimodal/map_3d/status", 10)
        self.pose_pub = self.create_publisher(PoseStamped, "/bimodal/localization/pose", 10)

        self.create_subscription(PointCloud2, self.native_local_cloud_topic, self.local_cloud_cb, 10)
        self.create_subscription(PointCloud2, self.native_global_cloud_topic, self.global_cloud_cb, 10)
        self.create_subscription(Odometry, self.native_odom_topic, self.odom_cb, 10)
        self.create_subscription(Path, self.native_path_topic, self.path_cb, 10)
        self.create_subscription(Int32MultiArray, self.native_map_status_topic, self.map_status_cb, 10)
        self.create_subscription(Float32MultiArray, self.native_esdf_topic, self.esdf_cb, 10)
        self.create_service(Trigger, "/bimodal/map_3d/save", self.save_cb)
        self.create_timer(1.0, self.publish_periodic_status)

        self.latest_pointcloud = None
        self.latest_local_cloud = None
        self.latest_status = None
        self.last_global_cloud_time = None
        self.last_local_cloud_time = None
        self.last_odom_time = None
        self.last_esdf_time = None
        self.fallback_used = False
        self.save_count = 0
        self.last_save_error = ""

        self.print_contract()

    def print_contract(self) -> None:
        self.get_logger().info(
            "map3d_adapter_node contract: inputs "
            f"local={self.native_local_cloud_topic}, global={self.native_global_cloud_topic}, "
            f"odom={self.native_odom_topic}, path={self.native_path_topic}, "
            f"map_status={self.native_map_status_topic}, esdf={self.native_esdf_topic}; "
            "outputs /bimodal/map_3d/local_registered, /bimodal/map_3d/pointcloud, "
            "/bimodal/map_3d/occupied, /bimodal/map_3d/status, /bimodal/localization/pose; "
            f"frame native={self.native_frame}, canonical={self.canonical_map_frame}, "
            f"assume_native_frame_equals_canonical={self.assume_native_frame_equals_canonical}, "
            f"fallback_local_cloud_as_global={self.enable_local_cloud_global_fallback}"
        )

    def local_cloud_cb(self, msg: PointCloud2) -> None:
        cloud = clone_cloud_with_frame(msg, self.canonical_map_frame)
        self.latest_local_cloud = cloud
        self.last_local_cloud_time = self.get_clock().now()
        self.local_pub.publish(cloud)
        if self.enable_local_cloud_global_fallback and self.latest_pointcloud is None:
            self.fallback_used = True
            self.get_logger().warn("FALLBACK_LOCAL_CLOUD_AS_GLOBAL_MAP: /Laser_map not received yet")
            self.latest_pointcloud = cloud
            self.pointcloud_pub.publish(cloud)
            self.occupied_pub.publish(cloud)

    def global_cloud_cb(self, msg: PointCloud2) -> None:
        cloud = clone_cloud_with_frame(msg, self.canonical_map_frame)
        self.latest_pointcloud = cloud
        self.last_global_cloud_time = self.get_clock().now()
        self.pointcloud_pub.publish(cloud)
        self.occupied_pub.publish(cloud)

    def odom_cb(self, msg: Odometry) -> None:
        pose = PoseStamped()
        pose.header = msg.header
        pose.header.frame_id = self.canonical_map_frame
        pose.pose = msg.pose.pose
        self.last_odom_time = self.get_clock().now()
        self.pose_pub.publish(pose)

    def path_cb(self, _msg: Path) -> None:
        pass

    def esdf_cb(self, _msg: Float32MultiArray) -> None:
        self.last_esdf_time = self.get_clock().now()

    def map_status_cb(self, msg: Int32MultiArray) -> None:
        self.latest_status = list(msg.data)
        self.publish_status("OK", "FAST_LIVO_MAP_STATUS", {"native_map_status": str(self.latest_status)})

    def publish_periodic_status(self) -> None:
        values = {
            "last_local_cloud_age_sec": self.age_text(self.last_local_cloud_time),
            "last_global_cloud_age_sec": self.age_text(self.last_global_cloud_time),
            "last_odom_age_sec": self.age_text(self.last_odom_time),
            "last_esdf_age_sec": self.age_text(self.last_esdf_time),
            "fallback_used": str(self.fallback_used),
            "last_save_error": self.last_save_error,
            "final_map_delivery_target": "/bimodal/map_3d/pointcloud",
        }
        level = "OK" if self.latest_pointcloud is not None else "WARN"
        message = "map3d adapter active" if self.latest_pointcloud is not None else "waiting for FAST-LIVO cloud"
        self.publish_status(level, message, values)

    def publish_status(self, level_name: str, message: str, values: Dict[str, str]) -> None:
        level = DiagnosticStatus.OK if level_name == "OK" else DiagnosticStatus.WARN
        status = DiagnosticStatus()
        status.name = "map3d_adapter_node"
        status.hardware_id = "fast_livo_adapter"
        status.level = level
        status.message = message
        status.values = [KeyValue(key=k, value=str(v)) for k, v in values.items()]
        array = DiagnosticArray()
        array.header.stamp = self.get_clock().now().to_msg()
        array.status = [status]
        self.status_pub.publish(array)

    def age_text(self, stamp) -> str:
        if stamp is None:
            return "NO_DATA"
        return f"{(self.get_clock().now() - stamp).nanoseconds / 1e9:.3f}"

    def save_cb(self, _request, response):
        os.makedirs(self.save_dir, exist_ok=True)
        stamp = time.strftime("%Y%m%d_%H%M%S")
        metadata_path = os.path.join(self.save_dir, f"bimodal_map3d_{stamp}.yaml")
        cloud = self.latest_pointcloud
        result = {
            "timestamp": stamp,
            "canonical_map_frame": self.canonical_map_frame,
            "final_map_delivery_target": "/bimodal/map_3d/pointcloud",
            "fallback_used": self.fallback_used,
        }
        try:
            if cloud is None:
                raise RuntimeError("no /bimodal/map_3d/pointcloud received yet")
            points = list(iter_xyz(cloud))
            pcd_path = os.path.join(self.save_dir, f"bimodal_map3d_{stamp}.pcd")
            self.write_ascii_pcd(pcd_path, points)
            result["pcd_path"] = pcd_path
            result["point_count"] = len(points)
            response.success = True
            response.message = f"saved ASCII PCD: {pcd_path} points={len(points)} metadata={metadata_path}"
            self.last_save_error = ""
        except Exception as exc:  # noqa: BLE001 - service must not crash node
            result["error"] = str(exc)
            response.success = False
            response.message = f"PCD save failed: {exc}; metadata saved to {metadata_path}"
            self.last_save_error = str(exc)
        self.write_metadata(metadata_path, result)
        self.save_count += 1
        return response

    @staticmethod
    def write_ascii_pcd(path: str, points: List[Tuple[float, float, float]]) -> None:
        with open(path, "w", encoding="utf-8") as f:
            f.write("# .PCD v0.7 - Point Cloud Data file format\n")
            f.write("VERSION 0.7\n")
            f.write("FIELDS x y z\n")
            f.write("SIZE 4 4 4\n")
            f.write("TYPE F F F\n")
            f.write("COUNT 1 1 1\n")
            f.write(f"WIDTH {len(points)}\n")
            f.write("HEIGHT 1\n")
            f.write("VIEWPOINT 0 0 0 1 0 0 0\n")
            f.write(f"POINTS {len(points)}\n")
            f.write("DATA ascii\n")
            for x, y, z in points:
                f.write(f"{x:.6f} {y:.6f} {z:.6f}\n")

    @staticmethod
    def write_metadata(path: str, values: Dict[str, object]) -> None:
        with open(path, "w", encoding="utf-8") as f:
            for key, value in values.items():
                f.write(f"{key}: {value}\n")


def main(args=None) -> None:
    rclpy.init(args=args)
    node = Map3DAdapter()
    try:
        rclpy.spin(node)
    finally:
        node.destroy_node()
        rclpy.shutdown()
