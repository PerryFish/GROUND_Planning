#!/usr/bin/env python3
import argparse
import csv
import math
import signal
import struct
from pathlib import Path

import numpy as np
import rclpy
from diagnostic_msgs.msg import DiagnosticArray, DiagnosticStatus, KeyValue
from rclpy.node import Node
from rclpy.qos import DurabilityPolicy, HistoryPolicy, QoSProfile, ReliabilityPolicy
from sensor_msgs.msg import PointCloud2, PointField
from sensor_msgs_py import point_cloud2


FIELDS = [
    PointField(name="x", offset=0, datatype=PointField.FLOAT32, count=1),
    PointField(name="y", offset=4, datatype=PointField.FLOAT32, count=1),
    PointField(name="z", offset=8, datatype=PointField.FLOAT32, count=1),
]


class RegisteredCloudAccumulator(Node):
    def __init__(self, args):
        super().__init__("p11_registered_cloud_accumulator")
        self.args = args
        self.voxels = {}
        self.last_stamp = None
        self.frame_id = ""
        self.input_count = 0
        self.nonempty_input_count = 0
        self.invalid_points = 0
        self.range_filtered_points = 0
        self.voxel_updates = 0
        self.publish_count = 0
        self.timestamp_reverse_count = 0
        self.metrics_csv = open(args.metrics_csv, "w", newline="")
        self.metrics_writer = csv.writer(self.metrics_csv)
        self.metrics_writer.writerow([
            "input_count", "stamp_sec", "frame_id", "input_points", "finite_points",
            "kept_points", "voxel_count", "published_count", "invalid_points_total",
            "range_filtered_points_total"
        ])

        sub_qos = QoSProfile(
            history=HistoryPolicy.KEEP_LAST,
            depth=10,
            reliability=ReliabilityPolicy.BEST_EFFORT,
            durability=DurabilityPolicy.VOLATILE,
        )
        pub_qos = QoSProfile(
            history=HistoryPolicy.KEEP_LAST,
            depth=1,
            reliability=ReliabilityPolicy.RELIABLE,
            durability=DurabilityPolicy.TRANSIENT_LOCAL,
        )
        self.map_pub = self.create_publisher(PointCloud2, args.output_topic, pub_qos)
        self.contract_pub = self.create_publisher(PointCloud2, args.contract_topic, pub_qos)
        self.increment_pub = self.create_publisher(PointCloud2, args.increment_topic, 10)
        self.status_pub = self.create_publisher(DiagnosticArray, args.status_topic, 10)
        self.create_subscription(PointCloud2, args.input_topic, self.cloud_cb, sub_qos)
        self.create_timer(1.0 / max(args.publish_rate, 0.1), self.publish_map)
        self.get_logger().info(
            f"P11 accumulator: input={args.input_topic}, output={args.output_topic}, "
            f"contract={args.contract_topic}, voxel={args.voxel_size}, max_range={args.max_range}, "
            f"max_voxels={args.max_voxels}"
        )

    def cloud_cb(self, msg: PointCloud2):
        stamp_sec = msg.header.stamp.sec + msg.header.stamp.nanosec * 1e-9
        if self.last_stamp is not None and stamp_sec < self.last_stamp:
            self.timestamp_reverse_count += 1
        self.last_stamp = stamp_sec
        self.frame_id = msg.header.frame_id or self.frame_id or self.args.frame_id
        self.input_count += 1
        try:
            arr = point_cloud2.read_points_numpy(msg, field_names=("x", "y", "z"), skip_nans=True)
            xyz = np.asarray(arr, dtype=np.float32).reshape(-1, 3)
        except Exception as exc:
            self.get_logger().warn(f"failed to read cloud: {exc}")
            return
        input_points = int(msg.width * msg.height)
        if xyz.size == 0:
            self.metrics_writer.writerow([self.input_count, stamp_sec, self.frame_id, input_points, 0, 0, len(self.voxels), self.publish_count, self.invalid_points, self.range_filtered_points])
            self.metrics_csv.flush()
            return
        finite_mask = np.isfinite(xyz).all(axis=1)
        finite = xyz[finite_mask]
        self.invalid_points += int(xyz.shape[0] - finite.shape[0])
        if finite.size == 0:
            return
        r = np.linalg.norm(finite[:, :3], axis=1)
        keep = (r >= self.args.min_range) & (r <= self.args.max_range)
        kept = finite[keep]
        self.range_filtered_points += int(finite.shape[0] - kept.shape[0])
        if kept.shape[0] > 0:
            self.nonempty_input_count += 1
        if self.args.point_stride > 1:
            kept = kept[:: self.args.point_stride]
        inc_points = []
        vs = self.args.voxel_size
        for p in kept:
            key = (int(math.floor(float(p[0]) / vs)), int(math.floor(float(p[1]) / vs)), int(math.floor(float(p[2]) / vs)))
            if key not in self.voxels:
                if len(self.voxels) >= self.args.max_voxels:
                    continue
                self.voxels[key] = (float(p[0]), float(p[1]), float(p[2]))
                inc_points.append(self.voxels[key])
        self.voxel_updates += len(inc_points)
        if inc_points:
            inc = point_cloud2.create_cloud(msg.header, FIELDS, inc_points)
            inc.header.frame_id = self.frame_id
            self.increment_pub.publish(inc)
        self.metrics_writer.writerow([
            self.input_count, stamp_sec, self.frame_id, input_points, int(finite.shape[0]),
            int(kept.shape[0]), len(self.voxels), self.publish_count, self.invalid_points,
            self.range_filtered_points
        ])
        self.metrics_csv.flush()

    def publish_map(self):
        if not self.voxels:
            return
        points = list(self.voxels.values())
        if self.args.publish_max_points > 0 and len(points) > self.args.publish_max_points:
            step = max(1, len(points) // self.args.publish_max_points)
            points = points[::step]
        header = self.get_clock().now().to_msg()
        from std_msgs.msg import Header
        h = Header()
        h.stamp = header
        h.frame_id = self.frame_id or self.args.frame_id
        msg = point_cloud2.create_cloud(h, FIELDS, points)
        self.map_pub.publish(msg)
        self.contract_pub.publish(msg)
        self.publish_count += 1
        st = DiagnosticStatus()
        st.level = DiagnosticStatus.OK
        st.name = "p11_registered_cloud_accumulator"
        st.message = "OK"
        st.values = [
            KeyValue(key="input_count", value=str(self.input_count)),
            KeyValue(key="voxel_count", value=str(len(self.voxels))),
            KeyValue(key="publish_count", value=str(self.publish_count)),
            KeyValue(key="timestamp_reverse_count", value=str(self.timestamp_reverse_count)),
        ]
        da = DiagnosticArray()
        da.header = h
        da.status = [st]
        self.status_pub.publish(da)

    def save_pcd(self):
        path = Path(self.args.final_pcd)
        path.parent.mkdir(parents=True, exist_ok=True)
        points = list(self.voxels.values())
        with open(path, "w") as f:
            f.write("# .PCD v0.7 - Point Cloud Data file format\n")
            f.write("VERSION 0.7\nFIELDS x y z\nSIZE 4 4 4\nTYPE F F F\nCOUNT 1 1 1\n")
            f.write(f"WIDTH {len(points)}\nHEIGHT 1\nVIEWPOINT 0 0 0 1 0 0 0\nPOINTS {len(points)}\nDATA ascii\n")
            for x, y, z in points:
                f.write(f"{x:.6f} {y:.6f} {z:.6f}\n")
        self.get_logger().info(f"saved final PCD: {path} points={len(points)}")
        self.metrics_csv.flush()
        self.metrics_csv.close()


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--input-topic", default="/cloud_registered")
    parser.add_argument("--output-topic", default="/validation/fast_livo/laser_map")
    parser.add_argument("--contract-topic", default="/Laser_map")
    parser.add_argument("--increment-topic", default="/validation/fast_livo/laser_map_increment")
    parser.add_argument("--status-topic", default="/validation/fast_livo/laser_map_status")
    parser.add_argument("--frame-id", default="camera_init")
    parser.add_argument("--voxel-size", type=float, default=0.15)
    parser.add_argument("--min-range", type=float, default=0.3)
    parser.add_argument("--max-range", type=float, default=120.0)
    parser.add_argument("--point-stride", type=int, default=1)
    parser.add_argument("--publish-rate", type=float, default=1.0)
    parser.add_argument("--publish-max-points", type=int, default=180000)
    parser.add_argument("--max-voxels", type=int, default=800000)
    parser.add_argument("--metrics-csv", required=True)
    parser.add_argument("--final-pcd", required=True)
    args = parser.parse_args()
    rclpy.init()
    node = RegisteredCloudAccumulator(args)
    stop = {"value": False}
    def handler(_signum, _frame):
        stop["value"] = True
    signal.signal(signal.SIGINT, handler)
    signal.signal(signal.SIGTERM, handler)
    try:
        while rclpy.ok() and not stop["value"]:
            rclpy.spin_once(node, timeout_sec=0.2)
    finally:
        node.publish_map()
        node.save_pcd()
        node.destroy_node()
        rclpy.shutdown()


if __name__ == "__main__":
    main()
