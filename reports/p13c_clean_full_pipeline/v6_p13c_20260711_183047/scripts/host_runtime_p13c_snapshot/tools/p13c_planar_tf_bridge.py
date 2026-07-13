#!/usr/bin/env python3
import math

import rclpy
from geometry_msgs.msg import TransformStamped
from nav_msgs.msg import Odometry
from rclpy.node import Node
from tf2_ros import StaticTransformBroadcaster, TransformBroadcaster


def yaw_from_quat(q):
    return math.atan2(2.0 * (q.w * q.z + q.x * q.y), 1.0 - 2.0 * (q.y * q.y + q.z * q.z))


def quat_from_yaw(yaw):
    from geometry_msgs.msg import Quaternion
    q = Quaternion()
    q.z = math.sin(yaw * 0.5)
    q.w = math.cos(yaw * 0.5)
    return q


class PlanarTFBridge(Node):
    def __init__(self):
        super().__init__("planar_tf_bridge")
        self.declare_parameter("use_sim_time", True)
        self.native_odom_topic = self.declare_parameter("native_odom_topic", "/aft_mapped_to_init").value
        self.ground_odom_topic = self.declare_parameter("ground_odom_topic", "/ground/odom").value
        self.map_frame = self.declare_parameter("map_frame", "map").value
        self.odom_frame = self.declare_parameter("odom_frame", "odom").value
        self.base_frame = self.declare_parameter("base_frame", "base_footprint").value
        self.base_link_frame = self.declare_parameter("base_link_frame", "base_link").value
        self.odom_pub = self.create_publisher(Odometry, self.ground_odom_topic, 20)
        self.tf_pub = TransformBroadcaster(self)
        self.static_pub = StaticTransformBroadcaster(self)
        self.create_subscription(Odometry, self.native_odom_topic, self.cb, 50)
        self.publish_static()

    def publish_static(self):
        t = TransformStamped()
        t.header.stamp = self.get_clock().now().to_msg()
        t.header.frame_id = self.base_frame
        t.child_frame_id = self.base_link_frame
        t.transform.rotation.w = 1.0
        self.static_pub.sendTransform(t)

    def cb(self, msg):
        stamp = msg.header.stamp
        p = msg.pose.pose.position
        yaw = yaw_from_quat(msg.pose.pose.orientation)
        q = quat_from_yaw(yaw)
        out = Odometry()
        out.header.stamp = stamp
        out.header.frame_id = self.odom_frame
        out.child_frame_id = self.base_frame
        out.pose.pose.position.x = p.x
        out.pose.pose.position.y = p.y
        out.pose.pose.position.z = 0.0
        out.pose.pose.orientation = q
        out.twist = msg.twist
        self.odom_pub.publish(out)
        map_odom = TransformStamped()
        map_odom.header.stamp = stamp
        map_odom.header.frame_id = self.map_frame
        map_odom.child_frame_id = self.odom_frame
        map_odom.transform.rotation.w = 1.0
        odom_base = TransformStamped()
        odom_base.header.stamp = stamp
        odom_base.header.frame_id = self.odom_frame
        odom_base.child_frame_id = self.base_frame
        odom_base.transform.translation.x = p.x
        odom_base.transform.translation.y = p.y
        odom_base.transform.translation.z = 0.0
        odom_base.transform.rotation = q
        self.tf_pub.sendTransform([map_odom, odom_base])


def main():
    rclpy.init()
    node = PlanarTFBridge()
    try:
        rclpy.spin(node)
    finally:
        node.destroy_node()
        rclpy.shutdown()


if __name__ == "__main__":
    main()
