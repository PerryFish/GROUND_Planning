#!/usr/bin/env python3

import argparse
import math
import time
from pathlib import Path

import rclpy
from geometry_msgs.msg import PoseStamped
from nav_msgs.msg import Odometry
from rclpy.serialization import deserialize_message
from rosbag2_py import ConverterOptions, SequentialReader, StorageOptions
from sensor_msgs.msg import NavSatFix


WGS84_A = 6378137.0
DEG_TO_RAD = math.pi / 180.0


def stamp_to_sec(stamp):
    return float(stamp.sec) + float(stamp.nanosec) * 1e-9


def navsat_to_local(lat, lon, alt, origin):
    origin_lat, origin_lon, origin_alt = origin
    lat_rad = lat * DEG_TO_RAD
    origin_lat_rad = origin_lat * DEG_TO_RAD
    x = (lon - origin_lon) * DEG_TO_RAD * math.cos((lat_rad + origin_lat_rad) * 0.5) * WGS84_A
    y = (lat - origin_lat) * DEG_TO_RAD * WGS84_A
    z = alt - origin_alt
    return x, y, z


def write_pose_tum(file_obj, pose_msg):
    p = pose_msg.pose.position
    q = pose_msg.pose.orientation
    file_obj.write(
        f"{stamp_to_sec(pose_msg.header.stamp):.9f} "
        f"{p.x:.9f} {p.y:.9f} {p.z:.9f} "
        f"{q.x:.9f} {q.y:.9f} {q.z:.9f} {q.w:.9f}\n"
    )


def write_odom_tum(file_obj, odom_msg):
    p = odom_msg.pose.pose.position
    q = odom_msg.pose.pose.orientation
    file_obj.write(
        f"{stamp_to_sec(odom_msg.header.stamp):.9f} "
        f"{p.x:.9f} {p.y:.9f} {p.z:.9f} "
        f"{q.x:.9f} {q.y:.9f} {q.z:.9f} {q.w:.9f}\n"
    )


def write_fix_tum(file_obj, fix_msg, origin):
    x, y, z = navsat_to_local(fix_msg.latitude, fix_msg.longitude, fix_msg.altitude, origin)
    file_obj.write(
        f"{stamp_to_sec(fix_msg.header.stamp):.9f} "
        f"{x:.9f} {y:.9f} {z:.9f} "
        "0.000000000 0.000000000 0.000000000 1.000000000\n"
    )


def parse_origin(origin_text):
    if origin_text is None:
        return None
    parts = [float(v.strip()) for v in origin_text.split(",")]
    if len(parts) != 3:
        raise ValueError("--origin must be 'lat,lon,alt'")
    return tuple(parts)


def convert_bag(args):
    bag_path = Path(args.bag).expanduser().resolve()
    out_dir = Path(args.output_dir).expanduser().resolve()
    out_dir.mkdir(parents=True, exist_ok=True)

    if not bag_path.exists():
        raise RuntimeError(f"bag path does not exist: {bag_path}")

    print(f"opening bag: {bag_path}", flush=True)
    reader = SequentialReader()
    reader.open(
        StorageOptions(uri=str(bag_path), storage_id=args.storage_id),
        ConverterOptions(input_serialization_format="cdr", output_serialization_format="cdr"),
    )

    msg_types = {topic.name: topic.type for topic in reader.get_all_topics_and_types()}
    has_localization = args.localization_topic in msg_types
    has_gnss = args.gnss_topic in msg_types
    has_slam_odom = args.slam_odom_topic in msg_types

    if not (has_localization or has_gnss or has_slam_odom):
        raise RuntimeError(
            "none of the requested topics were found in bag: "
            f"{args.localization_topic}, {args.gnss_topic}, {args.slam_odom_topic}"
        )

    localization_out = out_dir / args.localization_out
    gnss_out = out_dir / args.gnss_out
    slam_odom_out = out_dir / args.slam_odom_out
    origin = parse_origin(args.origin)
    localization_count = 0
    gnss_count = 0
    slam_odom_count = 0
    total_count = 0
    last_progress_time = time.monotonic()

    if has_localization:
        print(f"writing localization TUM: {localization_out}", flush=True)
    else:
        print(f"localization topic not found, skip: {args.localization_topic}", flush=True)

    if has_gnss:
        print(f"writing GNSS TUM:         {gnss_out}", flush=True)
    else:
        print(f"GNSS topic not found, skip: {args.gnss_topic}", flush=True)

    if has_slam_odom:
        print(f"writing SLAM odom TUM:    {slam_odom_out}", flush=True)
    else:
        print(f"SLAM odom topic not found, skip: {args.slam_odom_topic}", flush=True)

    with localization_out.open("w", encoding="utf-8") if has_localization else open("/dev/null", "w") as loc_file, \
            gnss_out.open("w", encoding="utf-8") if has_gnss else open("/dev/null", "w") as fix_file, \
            slam_odom_out.open("w", encoding="utf-8") if has_slam_odom else open("/dev/null", "w") as slam_file:
        while reader.has_next():
            topic, data, _ = reader.read_next()
            total_count += 1

            if topic == args.localization_topic and has_localization:
                msg = deserialize_message(data, PoseStamped)
                write_pose_tum(loc_file, msg)
                localization_count += 1
            elif topic == args.gnss_topic and has_gnss:
                msg = deserialize_message(data, NavSatFix)
                if not (math.isfinite(msg.latitude) and math.isfinite(msg.longitude) and math.isfinite(msg.altitude)):
                    continue
                if origin is None:
                    origin = (msg.latitude, msg.longitude, msg.altitude)
                write_fix_tum(fix_file, msg, origin)
                gnss_count += 1
            elif topic == args.slam_odom_topic and has_slam_odom:
                msg = deserialize_message(data, Odometry)
                write_odom_tum(slam_file, msg)
                slam_odom_count += 1

            now = time.monotonic()
            if now - last_progress_time >= args.progress_interval:
                print(
                    f"scanned={total_count}, localization={localization_count}, "
                    f"gnss={gnss_count}, slam_odom={slam_odom_count}",
                    flush=True,
                )
                last_progress_time = now

    if has_gnss and origin is None:
        raise RuntimeError(f"no valid GNSS fixes found on {args.gnss_topic}")

    print(f"scanned messages: {total_count}")
    if has_localization:
        print(f"localization tum: {localization_out} ({localization_count} poses)")
    if has_gnss:
        print(f"gnss tum:         {gnss_out} ({gnss_count} fixes)")
    if has_slam_odom:
        print(f"slam odom tum:    {slam_odom_out} ({slam_odom_count} poses)")
    if origin is not None:
        print(f"gnss origin:      lat={origin[0]:.9f}, lon={origin[1]:.9f}, alt={origin[2]:.6f}")


def main():
    parser = argparse.ArgumentParser(
        description="Convert /localization/pose and NavSatFix in a ROS2 bag to TUM trajectory files."
    )
    parser.add_argument("bag", help="ROS2 bag directory, e.g. rosbag2_2026_06_26-10_00_00")
    parser.add_argument("--output-dir", default="tum_output", help="output directory")
    parser.add_argument("--localization-topic", default="/localization/pose")
    parser.add_argument("--gnss-topic", default="/mavros/global_position/raw/fix")
    parser.add_argument("--slam-odom-topic", default="/aft_mapped_to_init")
    parser.add_argument("--localization-out", default="localization.tum")
    parser.add_argument("--gnss-out", default="gnss_ref.tum")
    parser.add_argument("--slam-odom-out", default="slam_odom.tum")
    parser.add_argument("--origin", default=None, help="optional fixed GNSS origin: lat,lon,alt")
    parser.add_argument("--storage-id", default="sqlite3", help="rosbag2 storage id, usually sqlite3")
    parser.add_argument("--progress-interval", type=float, default=2.0, help="seconds between progress prints")
    args = parser.parse_args()

    rclpy.init(args=None)
    try:
        convert_bag(args)
    finally:
        rclpy.shutdown()


if __name__ == "__main__":
    main()
