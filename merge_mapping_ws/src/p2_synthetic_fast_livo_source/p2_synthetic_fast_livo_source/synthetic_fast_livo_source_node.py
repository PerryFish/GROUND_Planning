import math
import struct
from typing import Iterable, List, Tuple

import rclpy
from geometry_msgs.msg import PoseStamped
from nav_msgs.msg import Odometry, Path
from rclpy.node import Node
from sensor_msgs.msg import PointCloud2, PointField
from std_msgs.msg import Float32MultiArray, Int32MultiArray


def make_cloud(points: Iterable[Tuple[float, float, float]], frame_id: str, stamp) -> PointCloud2:
    point_list = list(points)
    msg = PointCloud2()
    msg.header.stamp = stamp
    msg.header.frame_id = frame_id
    msg.height = 1
    msg.width = len(point_list)
    msg.fields = [
        PointField(name="x", offset=0, datatype=PointField.FLOAT32, count=1),
        PointField(name="y", offset=4, datatype=PointField.FLOAT32, count=1),
        PointField(name="z", offset=8, datatype=PointField.FLOAT32, count=1),
    ]
    msg.is_bigendian = False
    msg.point_step = 12
    msg.row_step = msg.point_step * msg.width
    msg.is_dense = True
    msg.data = b"".join(struct.pack("<fff", x, y, z) for x, y, z in point_list)
    return msg


class SyntheticFastLivoSource(Node):
    def __init__(self) -> None:
        super().__init__("synthetic_fast_livo_source_node")
        self.frame_id = self.declare_parameter("frame_id", "camera_init").value
        self.child_frame_id = self.declare_parameter("child_frame_id", "aft_mapped").value
        self.publish_rate_hz = float(self.declare_parameter("publish_rate_hz", 5.0).value)
        self.linear_speed_mps = float(self.declare_parameter("linear_speed_mps", 0.08).value)

        self.odom_pub = self.create_publisher(Odometry, "/aft_mapped_to_init", 10)
        self.local_cloud_pub = self.create_publisher(PointCloud2, "/cloud_registered", 10)
        self.global_cloud_pub = self.create_publisher(PointCloud2, "/Laser_map", 10)
        self.map_status_pub = self.create_publisher(Int32MultiArray, "/map_status", 10)
        self.path_pub = self.create_publisher(Path, "/path", 10)
        self.esdf_pub = self.create_publisher(Float32MultiArray, "/planning/esdf_map", 10)

        self.start_time = self.get_clock().now()
        self.seq = 0
        self.path = Path()
        self.path.header.frame_id = self.frame_id
        self.global_points: List[Tuple[float, float, float]] = []
        self.timer = self.create_timer(1.0 / max(self.publish_rate_hz, 0.1), self.timer_cb)
        self.get_logger().warn(
            "SYNTHETIC_SOURCE_ONLY_FOR_P2_ADAPTER_TEST: publishes FAST-LIVO-like topics for adapter validation only; "
            "it is not localization, mapping, odom, or a formal robot sensor interface."
        )

    def timer_cb(self) -> None:
        now = self.get_clock().now()
        stamp = now.to_msg()
        elapsed = (now - self.start_time).nanoseconds / 1e9
        x = self.linear_speed_mps * elapsed
        y = 0.2 * math.sin(0.4 * elapsed)

        odom = Odometry()
        odom.header.stamp = stamp
        odom.header.frame_id = self.frame_id
        odom.child_frame_id = self.child_frame_id
        odom.pose.pose.position.x = x
        odom.pose.pose.position.y = y
        odom.pose.pose.orientation.w = 1.0
        odom.twist.twist.linear.x = self.linear_speed_mps
        self.odom_pub.publish(odom)

        local_points = self.make_local_points(x, y)
        self.local_cloud_pub.publish(make_cloud(local_points, self.frame_id, stamp))
        self.global_points.extend(local_points[::4])
        self.global_points = self.global_points[-1500:]
        self.global_cloud_pub.publish(make_cloud(self.global_points, self.frame_id, stamp))

        status = Int32MultiArray()
        status.data = [len(self.global_points), 1500, len(local_points), self.seq]
        self.map_status_pub.publish(status)

        pose = PoseStamped()
        pose.header.stamp = stamp
        pose.header.frame_id = self.frame_id
        pose.pose = odom.pose.pose
        self.path.header.stamp = stamp
        self.path.poses.append(pose)
        self.path.poses = self.path.poses[-200:]
        self.path_pub.publish(self.path)

        esdf = Float32MultiArray()
        esdf.data = [0.15, 20.0, 20.0, 2.0, x, y, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0] + [1.0] * 16
        self.esdf_pub.publish(esdf)
        self.seq += 1

    @staticmethod
    def make_local_points(robot_x: float, robot_y: float) -> List[Tuple[float, float, float]]:
        points: List[Tuple[float, float, float]] = []
        for i in range(80):
            angle = -1.2 + i * (2.4 / 79.0)
            distance = 2.0 + 0.6 * math.sin(i * 0.31)
            x = robot_x + distance * math.cos(angle)
            y = robot_y + distance * math.sin(angle)
            z = 0.35 + 0.15 * math.sin(i * 0.17)
            points.append((x, y, z))
        for wall_y in (-3.0, 3.0):
            for i in range(40):
                x = robot_x - 3.0 + i * 0.15
                points.append((x, wall_y, 0.55))
        return points


def main(args=None) -> None:
    rclpy.init(args=args)
    node = SyntheticFastLivoSource()
    try:
        rclpy.spin(node)
    finally:
        node.destroy_node()
        rclpy.shutdown()
