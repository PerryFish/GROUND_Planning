import math
from typing import Optional, Tuple

import rclpy
from diagnostic_msgs.msg import DiagnosticArray, DiagnosticStatus, KeyValue
from nav_msgs.msg import Odometry
from rclpy.node import Node
from std_msgs.msg import Bool, Int32MultiArray, String


class LocalizationStatusMonitor(Node):
    def __init__(self) -> None:
        super().__init__("localization_status_monitor_node")

        self.odom_timeout_sec = float(self.declare_parameter("odom_timeout_sec", 1.0).value)
        self.max_linear_speed_mps = float(self.declare_parameter("max_linear_speed_mps", 3.0).value)
        self.max_pose_jump_m = float(self.declare_parameter("max_pose_jump_m", 1.0).value)
        self.stable_dwell_sec = float(self.declare_parameter("stable_dwell_sec", 2.0).value)
        self.publish_explore_resume = bool(self.declare_parameter("publish_explore_resume", True).value)
        self.default_source = self.declare_parameter("default_source", "fast_livo").value

        self.status_pub = self.create_publisher(DiagnosticArray, "/bimodal/localization/status", 10)
        self.drift_pub = self.create_publisher(Bool, "/bimodal/localization/drift_warning", 10)
        self.source_pub = self.create_publisher(String, "/bimodal/localization/source", 10)
        self.resume_pub = self.create_publisher(Bool, "explore/resume", 10)

        self.create_subscription(Odometry, "/ground/odom", self.ground_odom_cb, 10)
        self.create_subscription(Odometry, "/aft_mapped_to_init", self.native_odom_cb, 10)
        self.create_subscription(Int32MultiArray, "/map_status", self.map_status_cb, 10)
        self.create_subscription(Bool, "/gnss/anomaly", self.gnss_anomaly_cb, 10)
        self.create_timer(0.5, self.timer_cb)

        self.last_odom_time = None
        self.last_native_odom_time = None
        self.last_map_status_time = None
        self.last_pose: Optional[Tuple[float, float, float]] = None
        self.last_pose_time = None
        self.gnss_anomaly = False
        self.status = "WARN"
        self.reason = "waiting_for_odom"
        self.ok_since = None
        self.last_resume_state: Optional[bool] = None
        self.pose_jump_detected = False

        self.get_logger().info(
            "localization_status_monitor_node contract: inputs /ground/odom, /aft_mapped_to_init, "
            "/map_status, /gnss/anomaly; outputs /bimodal/localization/status, "
            "/bimodal/localization/drift_warning, /bimodal/localization/source, explore/resume; "
            "does not publish velocity commands."
        )

    def ground_odom_cb(self, msg: Odometry) -> None:
        now = self.get_clock().now()
        pose = (msg.pose.pose.position.x, msg.pose.pose.position.y, msg.pose.pose.position.z)
        if self.last_pose is not None and self.last_pose_time is not None:
            dt = max((now - self.last_pose_time).nanoseconds / 1e9, 1e-6)
            jump = math.dist(pose, self.last_pose)
            speed = jump / dt
            if jump > self.max_pose_jump_m or speed > self.max_linear_speed_mps:
                self.pose_jump_detected = True
                self.reason = f"pose_jump_or_speed jump={jump:.3f} speed={speed:.3f}"
        self.last_pose = pose
        self.last_pose_time = now
        self.last_odom_time = now

    def native_odom_cb(self, _msg: Odometry) -> None:
        self.last_native_odom_time = self.get_clock().now()

    def map_status_cb(self, _msg: Int32MultiArray) -> None:
        self.last_map_status_time = self.get_clock().now()

    def gnss_anomaly_cb(self, msg: Bool) -> None:
        self.gnss_anomaly = bool(msg.data)

    def timer_cb(self) -> None:
        now = self.get_clock().now()
        new_status = "OK"
        reason = "localization_stable"

        if self.last_odom_time is None:
            new_status = "WARN"
            reason = "waiting_for_ground_odom"
        else:
            age = (now - self.last_odom_time).nanoseconds / 1e9
            if age > self.odom_timeout_sec:
                new_status = "UNSTABLE"
                reason = f"ground_odom_timeout age={age:.3f}s"

        if self.pose_jump_detected:
            new_status = "UNSTABLE"
            reason = self.reason
            self.pose_jump_detected = False

        if self.gnss_anomaly and new_status == "OK":
            new_status = "WARN"
            reason = "gnss_anomaly_true"

        self.status = new_status
        self.reason = reason

        if new_status == "OK":
            if self.ok_since is None:
                self.ok_since = now
        else:
            self.ok_since = None

        stable_ok = (
            new_status == "OK"
            and self.ok_since is not None
            and (now - self.ok_since).nanoseconds / 1e9 >= self.stable_dwell_sec
        )
        if self.publish_explore_resume:
            if new_status == "UNSTABLE":
                self.publish_resume(False)
            elif stable_ok:
                self.publish_resume(True)

        self.publish_status()

    def publish_resume(self, value: bool) -> None:
        if self.last_resume_state == value:
            return
        msg = Bool()
        msg.data = value
        self.resume_pub.publish(msg)
        self.last_resume_state = value
        self.get_logger().warn(f"explore/resume={value} due_to_localization_status={self.status}")

    def publish_status(self) -> None:
        source = String()
        source.data = self.default_source
        self.source_pub.publish(source)

        drift = Bool()
        drift.data = self.status == "UNSTABLE"
        self.drift_pub.publish(drift)

        diagnostic = DiagnosticStatus()
        diagnostic.name = "localization_status_monitor_node"
        diagnostic.hardware_id = self.default_source
        diagnostic.level = {
            "OK": DiagnosticStatus.OK,
            "WARN": DiagnosticStatus.WARN,
            "UNSTABLE": DiagnosticStatus.ERROR,
        }.get(self.status, DiagnosticStatus.WARN)
        diagnostic.message = self.status
        diagnostic.values = [
            KeyValue(key="reason", value=self.reason),
            KeyValue(key="odom_timeout_sec", value=str(self.odom_timeout_sec)),
            KeyValue(key="max_linear_speed_mps", value=str(self.max_linear_speed_mps)),
            KeyValue(key="max_pose_jump_m", value=str(self.max_pose_jump_m)),
            KeyValue(key="gnss_anomaly", value=str(self.gnss_anomaly)),
            KeyValue(key="publish_explore_resume", value=str(self.publish_explore_resume)),
            KeyValue(key="velocity_command_published", value="NO"),
        ]
        array = DiagnosticArray()
        array.header.stamp = self.get_clock().now().to_msg()
        array.status = [diagnostic]
        self.status_pub.publish(array)


def main(args=None) -> None:
    rclpy.init(args=args)
    node = LocalizationStatusMonitor()
    try:
        rclpy.spin(node)
    finally:
        node.destroy_node()
        rclpy.shutdown()
