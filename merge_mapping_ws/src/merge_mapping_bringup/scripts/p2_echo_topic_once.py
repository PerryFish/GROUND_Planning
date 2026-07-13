#!/usr/bin/env python3
import argparse
import sys
import time

import rclpy
from rclpy.qos import DurabilityPolicy, HistoryPolicy, QoSProfile, ReliabilityPolicy
from rosidl_runtime_py.utilities import get_message


def _get_nested_attr(obj, names):
    current = obj
    for name in names:
        if not hasattr(current, name):
            return None
        current = getattr(current, name)
    return current


def _frame_id(msg):
    header = getattr(msg, "header", None)
    if header is not None and hasattr(header, "frame_id"):
        return header.frame_id
    return ""


def _stamp(msg):
    header = getattr(msg, "header", None)
    stamp = getattr(header, "stamp", None) if header is not None else None
    if stamp is None:
        return ""
    return f"{stamp.sec}.{stamp.nanosec:09d}"


def _extra_summary(msg):
    parts = []
    data = getattr(msg, "data", None)
    if data is not None:
        try:
            parts.append(f"data_len={len(data)}")
        except TypeError:
            parts.append(f"data={data}")
    width = getattr(msg, "width", None)
    height = getattr(msg, "height", None)
    if width is not None:
        parts.append(f"width={width}")
    if height is not None:
        parts.append(f"height={height}")
    child = getattr(msg, "child_frame_id", None)
    if child:
        parts.append(f"child_frame_id={child}")
    pose_frame = _get_nested_attr(msg, ["pose", "header", "frame_id"])
    if pose_frame:
        parts.append(f"pose_frame_id={pose_frame}")
    return " ".join(parts)


def main():
    parser = argparse.ArgumentParser(description="Subscribe once to a ROS 2 topic using an expected message type.")
    parser.add_argument("topic")
    parser.add_argument("msg_type", help="Example: nav_msgs/msg/Odometry")
    parser.add_argument("--timeout", type=float, default=5.0)
    parser.add_argument("--transient-local", action="store_true")
    args = parser.parse_args()

    try:
        msg_cls = get_message(args.msg_type)
    except Exception as exc:
        print(f"topic={args.topic} status=FAIL reason=type_import_failed type={args.msg_type} error={exc}")
        return 2

    rclpy.init(args=None)
    node = rclpy.create_node("p2_topic_echo_once")
    received = {"msg": None}

    qos = QoSProfile(
        history=HistoryPolicy.KEEP_LAST,
        depth=10,
        reliability=ReliabilityPolicy.BEST_EFFORT,
        durability=DurabilityPolicy.TRANSIENT_LOCAL if args.transient_local else DurabilityPolicy.VOLATILE,
    )

    def callback(msg):
        received["msg"] = msg

    node.create_subscription(msg_cls, args.topic, callback, qos)
    deadline = time.monotonic() + args.timeout
    try:
        while rclpy.ok() and time.monotonic() < deadline and received["msg"] is None:
            rclpy.spin_once(node, timeout_sec=0.1)
    finally:
        node.destroy_node()
        rclpy.shutdown()

    msg = received["msg"]
    if msg is None:
        print(f"topic={args.topic} status=PARTIAL reason=echo_timeout type={args.msg_type}")
        return 1

    frame_id = _frame_id(msg)
    stamp = _stamp(msg)
    extra = _extra_summary(msg)
    print(
        f"topic={args.topic} status=PASS reason=message_received type={args.msg_type} "
        f"frame_id={frame_id or 'NONE'} stamp={stamp or 'NONE'} {extra}".strip()
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
