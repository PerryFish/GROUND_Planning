import csv
import math
from pathlib import Path

import numpy as np
import rclpy
from diagnostic_msgs.msg import DiagnosticArray, DiagnosticStatus, KeyValue
from rclpy.node import Node
from rclpy.qos import DurabilityPolicy, HistoryPolicy, QoSProfile, ReliabilityPolicy
from sensor_msgs.msg import PointCloud2, PointField
from sensor_msgs_py import point_cloud2
from std_msgs.msg import Header


FIELDS = [
    PointField(name="x", offset=0, datatype=PointField.FLOAT32, count=1),
    PointField(name="y", offset=4, datatype=PointField.FLOAT32, count=1),
    PointField(name="z", offset=8, datatype=PointField.FLOAT32, count=1),
]


def stamp_to_float(stamp) -> float:
    return float(stamp.sec) + float(stamp.nanosec) * 1e-9


class P12RegisteredCloudAccumulator(Node):
    def __init__(self) -> None:
        super().__init__("p12_registered_cloud_accumulator")
        self.input_topic = self.declare_parameter("input_topic", "/cloud_registered").value
        self.output_topic = self.declare_parameter("output_topic", "/validation/fast_livo/laser_map").value
        self.contract_topic = self.declare_parameter("contract_topic", "/Laser_map").value
        self.increment_topic = self.declare_parameter("increment_topic", "/validation/fast_livo/laser_map_increment").value
        self.status_topic = self.declare_parameter("status_topic", "/validation/fast_livo/laser_map_status").value
        self.frame_id_default = self.declare_parameter("frame_id", "camera_init").value
        self.voxel_size = float(self.declare_parameter("voxel_size", 0.15).value)
        self.min_range = float(self.declare_parameter("min_range", 0.3).value)
        self.max_range = float(self.declare_parameter("max_range", 120.0).value)
        self.point_stride = int(self.declare_parameter("point_stride", 1).value)
        self.publish_period_sec = 1.0 / max(float(self.declare_parameter("publish_rate", 1.0).value), 0.1)
        self.publish_max_points = int(self.declare_parameter("publish_max_points", 180000).value)
        self.max_voxels = int(self.declare_parameter("max_voxels", 800000).value)
        self.metrics_csv_path = self.declare_parameter("metrics_csv", "").value
        self.final_pcd_path = self.declare_parameter("final_pcd", "").value

        self.voxels = {}
        self.latest_input_stamp = None
        self.latest_input_stamp_sec = None
        self.last_publish_stamp_sec = None
        self.last_input_stamp_sec = None
        self.frame_id = self.frame_id_default
        self.input_count = 0
        self.nonempty_input_count = 0
        self.invalid_points = 0
        self.range_filtered_points = 0
        self.voxel_updates = 0
        self.publish_count = 0
        self.timestamp_reverse_count = 0
        self.memory_limit_drop_count = 0

        self.metrics_csv = None
        self.metrics_writer = None
        if self.metrics_csv_path:
            Path(self.metrics_csv_path).parent.mkdir(parents=True, exist_ok=True)
            self.metrics_csv = open(self.metrics_csv_path, "w", newline="", encoding="utf-8")
            self.metrics_writer = csv.writer(self.metrics_csv)
            self.metrics_writer.writerow([
                "input_count", "input_stamp_sec", "frame_id", "input_points", "finite_points",
                "kept_points", "new_voxels", "voxel_count", "publish_count",
                "timestamp_reverse_count", "invalid_points_total", "range_filtered_points_total",
                "memory_limit_drop_count",
            ])

        sub_qos = QoSProfile(
            history=HistoryPolicy.KEEP_LAST,
            depth=50,
            reliability=ReliabilityPolicy.BEST_EFFORT,
            durability=DurabilityPolicy.VOLATILE,
        )
        pub_qos = QoSProfile(
            history=HistoryPolicy.KEEP_LAST,
            depth=1,
            reliability=ReliabilityPolicy.RELIABLE,
            durability=DurabilityPolicy.TRANSIENT_LOCAL,
        )
        self.map_pub = self.create_publisher(PointCloud2, self.output_topic, pub_qos)
        self.contract_pub = self.create_publisher(PointCloud2, self.contract_topic, pub_qos)
        self.increment_pub = self.create_publisher(PointCloud2, self.increment_topic, 10)
        self.status_pub = self.create_publisher(DiagnosticArray, self.status_topic, 10)
        self.create_subscription(PointCloud2, self.input_topic, self.cloud_cb, sub_qos)
        self.get_logger().info(
            f"P12 accumulator uses input header-time publishing: input={self.input_topic}, "
            f"output={self.output_topic}, contract={self.contract_topic}, period={self.publish_period_sec:.3f}s"
        )

    def cloud_cb(self, msg: PointCloud2) -> None:
        stamp_sec = stamp_to_float(msg.header.stamp)
        if self.last_input_stamp_sec is not None and stamp_sec < self.last_input_stamp_sec:
            self.timestamp_reverse_count += 1
        self.last_input_stamp_sec = stamp_sec
        self.latest_input_stamp = msg.header.stamp
        self.latest_input_stamp_sec = stamp_sec
        self.frame_id = msg.header.frame_id or self.frame_id or self.frame_id_default
        self.input_count += 1

        try:
            arr = point_cloud2.read_points_numpy(msg, field_names=("x", "y", "z"), skip_nans=True)
            xyz = np.asarray(arr, dtype=np.float32).reshape(-1, 3)
        except Exception as exc:
            self.get_logger().warn(f"failed to read cloud: {exc}")
            return
        input_points = int(msg.width * msg.height)
        finite_mask = np.isfinite(xyz).all(axis=1) if xyz.size else np.zeros((0,), dtype=bool)
        finite = xyz[finite_mask]
        self.invalid_points += int(xyz.shape[0] - finite.shape[0])
        if finite.size == 0:
            self.write_metrics(stamp_sec, input_points, 0, 0, 0)
            return
        ranges = np.linalg.norm(finite[:, :3], axis=1)
        keep = (ranges >= self.min_range) & (ranges <= self.max_range)
        kept = finite[keep]
        self.range_filtered_points += int(finite.shape[0] - kept.shape[0])
        if self.point_stride > 1:
            kept = kept[:: self.point_stride]
        if kept.shape[0] > 0:
            self.nonempty_input_count += 1

        new_points = []
        vs = self.voxel_size
        for p in kept:
            key = (
                int(math.floor(float(p[0]) / vs)),
                int(math.floor(float(p[1]) / vs)),
                int(math.floor(float(p[2]) / vs)),
            )
            if key in self.voxels:
                continue
            if len(self.voxels) >= self.max_voxels:
                self.memory_limit_drop_count += 1
                continue
            value = (float(p[0]), float(p[1]), float(p[2]))
            self.voxels[key] = value
            new_points.append(value)
        self.voxel_updates += len(new_points)
        if new_points:
            inc = point_cloud2.create_cloud(msg.header, FIELDS, new_points)
            inc.header.frame_id = self.frame_id
            self.increment_pub.publish(inc)
        self.write_metrics(stamp_sec, input_points, int(finite.shape[0]), int(kept.shape[0]), len(new_points))

        if self.last_publish_stamp_sec is None or stamp_sec - self.last_publish_stamp_sec >= self.publish_period_sec:
            self.publish_map(msg.header.stamp)
            self.last_publish_stamp_sec = stamp_sec

    def write_metrics(self, stamp_sec, input_points, finite_points, kept_points, new_voxels) -> None:
        if not self.metrics_writer:
            return
        self.metrics_writer.writerow([
            self.input_count, f"{stamp_sec:.9f}", self.frame_id, input_points, finite_points,
            kept_points, new_voxels, len(self.voxels), self.publish_count,
            self.timestamp_reverse_count, self.invalid_points, self.range_filtered_points,
            self.memory_limit_drop_count,
        ])
        self.metrics_csv.flush()

    def publish_map(self, stamp) -> None:
        if not self.voxels:
            return
        points = list(self.voxels.values())
        if self.publish_max_points > 0 and len(points) > self.publish_max_points:
            step = max(1, len(points) // self.publish_max_points)
            points = points[::step]
        header = Header()
        header.stamp = stamp
        header.frame_id = self.frame_id or self.frame_id_default
        msg = point_cloud2.create_cloud(header, FIELDS, points)
        self.map_pub.publish(msg)
        self.contract_pub.publish(msg)
        self.publish_count += 1
        self.publish_status(header)

    def publish_status(self, header: Header) -> None:
        st = DiagnosticStatus()
        st.level = DiagnosticStatus.OK
        st.name = "p12_registered_cloud_accumulator"
        st.message = "OK_INPUT_HEADER_TIME"
        st.values = [
            KeyValue(key="input_count", value=str(self.input_count)),
            KeyValue(key="voxel_count", value=str(len(self.voxels))),
            KeyValue(key="publish_count", value=str(self.publish_count)),
            KeyValue(key="timestamp_reverse_count", value=str(self.timestamp_reverse_count)),
            KeyValue(key="latest_input_stamp_sec", value=f"{self.latest_input_stamp_sec:.9f}"),
            KeyValue(key="memory_limit_drop_count", value=str(self.memory_limit_drop_count)),
        ]
        da = DiagnosticArray()
        da.header = header
        da.status = [st]
        self.status_pub.publish(da)

    def save_pcd(self) -> None:
        if not self.final_pcd_path:
            return
        path = Path(self.final_pcd_path)
        path.parent.mkdir(parents=True, exist_ok=True)
        points = list(self.voxels.values())
        with open(path, "w", encoding="utf-8") as f:
            f.write("# .PCD v0.7 - Point Cloud Data file format\n")
            f.write("VERSION 0.7\nFIELDS x y z\nSIZE 4 4 4\nTYPE F F F\nCOUNT 1 1 1\n")
            f.write(f"WIDTH {len(points)}\nHEIGHT 1\nVIEWPOINT 0 0 0 1 0 0 0\nPOINTS {len(points)}\nDATA ascii\n")
            for x, y, z in points:
                f.write(f"{x:.6f} {y:.6f} {z:.6f}\n")
        self.get_logger().info(f"saved final PCD: {path} points={len(points)}")

    def destroy_node(self) -> bool:
        if self.latest_input_stamp is not None:
            self.publish_map(self.latest_input_stamp)
        self.save_pcd()
        if self.metrics_csv:
            self.metrics_csv.flush()
            self.metrics_csv.close()
        return super().destroy_node()


def main(args=None) -> None:
    rclpy.init(args=args)
    node = P12RegisteredCloudAccumulator()
    try:
        rclpy.spin(node)
    finally:
        node.destroy_node()
        rclpy.shutdown()
