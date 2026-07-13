from typing import Optional

import rclpy
from geometry_msgs.msg import TransformStamped
from nav_msgs.msg import Odometry
from rclpy.node import Node
from tf2_ros import StaticTransformBroadcaster, TransformBroadcaster


class GroundTFBridge(Node):
    def __init__(self) -> None:
        super().__init__("ground_tf_bridge_node")

        self.native_odom_topic = self.declare_parameter("native_odom_topic", "/aft_mapped_to_init").value
        self.publish_ground_odom_topic = self.declare_parameter("publish_ground_odom_topic", "/ground/odom").value
        self.publish_compat_odom_topic = self.declare_parameter("publish_compat_odom_topic", "/odom").value
        self.canonical_map_frame = self.declare_parameter("canonical_map_frame", "bimodal/map").value
        self.ground_odom_frame = self.declare_parameter("ground_odom_frame", "ground/odom").value
        self.ground_base_frame = self.declare_parameter("ground_base_frame", "ground/base_link").value
        self.ground_base_footprint_frame = self.declare_parameter(
            "ground_base_footprint_frame", "ground/base_footprint"
        ).value
        self.compat_map_frame = self.declare_parameter("compat_map_frame", "map").value
        self.compat_odom_frame = self.declare_parameter("compat_odom_frame", "odom").value
        self.compat_base_frame = self.declare_parameter("compat_base_frame", "base_link").value
        self.compat_base_footprint_frame = self.declare_parameter(
            "compat_base_footprint_frame", "base_footprint"
        ).value
        self.publish_compat_frames = bool(self.declare_parameter("publish_compat_frames", True).value)
        self.publish_canonical_frames = bool(self.declare_parameter("publish_canonical_frames", True).value)
        self.publish_tf = bool(self.declare_parameter("publish_tf", True).value)
        self.identity_map_to_odom = bool(self.declare_parameter("identity_map_to_odom", True).value)
        self.base_to_footprint_zero_tf = bool(self.declare_parameter("base_to_footprint_zero_tf", True).value)

        self.ground_odom_pub = self.create_publisher(Odometry, self.publish_ground_odom_topic, 10)
        self.compat_odom_pub = self.create_publisher(Odometry, self.publish_compat_odom_topic, 10)
        self.tf_broadcaster = TransformBroadcaster(self)
        self.static_broadcaster = StaticTransformBroadcaster(self)
        self.create_subscription(Odometry, self.native_odom_topic, self.odom_cb, 10)
        self.create_timer(1.0, self.timer_cb)

        self.last_odom_time: Optional[rclpy.time.Time] = None
        self.warned_no_odom = False
        self.publish_static_transforms()
        self.get_logger().info(
            "ground_tf_bridge_node contract: input "
            f"{self.native_odom_topic}; outputs {self.publish_ground_odom_topic}, "
            f"{self.publish_compat_odom_topic}; canonical TF {self.canonical_map_frame} -> "
            f"{self.ground_odom_frame} -> {self.ground_base_frame} -> {self.ground_base_footprint_frame}; "
            f"compat TF {self.compat_map_frame} -> {self.compat_odom_frame} -> {self.compat_base_frame} -> "
            f"{self.compat_base_footprint_frame}; publish_tf={self.publish_tf}, "
            f"publish_compat_frames={self.publish_compat_frames}, publish_canonical_frames={self.publish_canonical_frames}"
        )
        self.get_logger().warn(
            "P1 bridge does not modify FAST-LIVO camera_init -> aft_mapped TF; it only publishes adapter TF."
        )

    def timer_cb(self) -> None:
        if self.last_odom_time is None and not self.warned_no_odom:
            self.warned_no_odom = True
            self.get_logger().warn("No native odom received yet; bridge remains alive and publishes no dynamic odom TF")

    def odom_cb(self, msg: Odometry) -> None:
        stamp = msg.header.stamp if msg.header.stamp.sec or msg.header.stamp.nanosec else self.get_clock().now().to_msg()
        self.last_odom_time = self.get_clock().now()

        if self.publish_canonical_frames:
            ground = self.convert_odom(msg, self.ground_odom_frame, self.ground_base_frame, stamp)
            self.ground_odom_pub.publish(ground)
            if self.publish_tf:
                self.publish_dynamic_tf(self.ground_odom_frame, self.ground_base_frame, ground, stamp)
                if self.identity_map_to_odom:
                    self.publish_identity_tf(self.canonical_map_frame, self.ground_odom_frame, stamp)

        if self.publish_compat_frames:
            compat = self.convert_odom(msg, self.compat_odom_frame, self.compat_base_frame, stamp)
            self.compat_odom_pub.publish(compat)
            if self.publish_tf:
                self.publish_dynamic_tf(self.compat_odom_frame, self.compat_base_frame, compat, stamp)
                if self.identity_map_to_odom:
                    self.publish_identity_tf(self.compat_map_frame, self.compat_odom_frame, stamp)

    @staticmethod
    def convert_odom(msg: Odometry, frame_id: str, child_frame_id: str, stamp) -> Odometry:
        out = Odometry()
        out.header = msg.header
        out.header.stamp = stamp
        out.header.frame_id = frame_id
        out.child_frame_id = child_frame_id
        out.pose = msg.pose
        out.twist = msg.twist
        return out

    def publish_dynamic_tf(self, parent: str, child: str, odom: Odometry, stamp) -> None:
        transform = TransformStamped()
        transform.header.stamp = stamp
        transform.header.frame_id = parent
        transform.child_frame_id = child
        transform.transform.translation.x = odom.pose.pose.position.x
        transform.transform.translation.y = odom.pose.pose.position.y
        transform.transform.translation.z = odom.pose.pose.position.z
        transform.transform.rotation = odom.pose.pose.orientation
        self.tf_broadcaster.sendTransform(transform)

    def publish_identity_tf(self, parent: str, child: str, stamp) -> None:
        transform = TransformStamped()
        transform.header.stamp = stamp
        transform.header.frame_id = parent
        transform.child_frame_id = child
        transform.transform.rotation.w = 1.0
        self.tf_broadcaster.sendTransform(transform)

    def publish_static_transforms(self) -> None:
        if not self.base_to_footprint_zero_tf:
            return
        transforms = []
        if self.publish_canonical_frames:
            transforms.append(self.zero_static(self.ground_base_frame, self.ground_base_footprint_frame))
        if self.publish_compat_frames:
            transforms.append(self.zero_static(self.compat_base_frame, self.compat_base_footprint_frame))
        if transforms:
            self.static_broadcaster.sendTransform(transforms)

    def zero_static(self, parent: str, child: str) -> TransformStamped:
        transform = TransformStamped()
        transform.header.stamp = self.get_clock().now().to_msg()
        transform.header.frame_id = parent
        transform.child_frame_id = child
        transform.transform.rotation.w = 1.0
        return transform


def main(args=None) -> None:
    rclpy.init(args=args)
    node = GroundTFBridge()
    try:
        rclpy.spin(node)
    finally:
        node.destroy_node()
        rclpy.shutdown()
