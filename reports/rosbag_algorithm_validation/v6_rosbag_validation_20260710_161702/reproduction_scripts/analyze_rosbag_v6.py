#!/usr/bin/env python3
import argparse
import csv
import json
import math
import pathlib
import sqlite3
import statistics
from collections import defaultdict

import yaml

import rclpy
from rclpy.serialization import deserialize_message
from rosidl_runtime_py.utilities import get_message
import rosbag2_py


KEY_TOPICS = [
    "/livox/lidar",
    "/livox/imu",
    "/usb_cam/left/image_raw",
    "/mavros/global_position/raw/fix",
    "/mavros/global_position/raw/gps_vel",
    "/mavros/global_position/raw/satellites",
    "/localization/pose",
    "/aft_mapped_to_init",
    "/cloud_registered",
    "/Laser_map",
    "/slam/pose",
    "/map_status",
    "/tf",
    "/tf_static",
    "/odom",
    "/path",
]


def stamp_to_float(stamp):
    return float(stamp.sec) + float(stamp.nanosec) * 1e-9


def quat_yaw(q):
    siny_cosp = 2.0 * (q.w * q.z + q.x * q.y)
    cosy_cosp = 1.0 - 2.0 * (q.y * q.y + q.z * q.z)
    return math.atan2(siny_cosp, cosy_cosp)


def angle_delta(a, b):
    d = b - a
    while d > math.pi:
        d -= 2.0 * math.pi
    while d < -math.pi:
        d += 2.0 * math.pi
    return d


def load_metadata(bag):
    return yaml.safe_load((bag / "metadata.yaml").read_text())["rosbag2_bagfile_information"]


def sqlite_path(bag):
    paths = sorted(bag.glob("*.db3"))
    if not paths:
        raise RuntimeError("no sqlite3 db3 file found")
    return paths[0]


def sqlite_topic_tables(bag):
    conn = sqlite3.connect(str(sqlite_path(bag)))
    topics = {}
    for row in conn.execute("select id,name,type,serialization_format,offered_qos_profiles from topics"):
        topics[row[1]] = {
            "id": row[0],
            "type": row[2],
            "serialization_format": row[3],
            "qos": row[4],
        }
    return conn, topics


def write_inventory(bag, out):
    meta = load_metadata(bag)
    rows = []
    for t in meta.get("topics_with_message_count", []):
        md = t["topic_metadata"]
        rows.append({
            "topic": md["name"],
            "type": md["type"],
            "message_count": t["message_count"],
            "serialization_format": md.get("serialization_format", ""),
            "qos": repr(md.get("offered_qos_profiles", "")),
        })
    with (out / "01_topic_inventory.csv").open("w", newline="") as f:
        w = csv.DictWriter(f, fieldnames=["topic", "type", "message_count", "serialization_format", "qos"])
        w.writeheader()
        w.writerows(rows)
    by_type = defaultdict(lambda: [0, 0])
    for r in rows:
        by_type[r["type"]][0] += 1
        by_type[r["type"]][1] += int(r["message_count"])
    with (out / "01_message_type_inventory.csv").open("w", newline="") as f:
        w = csv.writer(f)
        w.writerow(["type", "topic_count", "message_count"])
        for typ, vals in sorted(by_type.items()):
            w.writerow([typ, vals[0], vals[1]])


def write_rate_stats(bag, out):
    conn, topics = sqlite_topic_tables(bag)
    rows = []
    anomalies = []
    for name, info in sorted(topics.items()):
        times = [r[0] for r in conn.execute("select timestamp from messages where topic_id=? order by timestamp", (info["id"],))]
        if len(times) <= 1:
            rows.append([name, info["type"], len(times), "", "", "", "", 0, 0, 0])
            continue
        dt = [(times[i] - times[i - 1]) / 1e9 for i in range(1, len(times))]
        rev = sum(1 for x in dt if x < 0)
        dup = sum(1 for x in dt if x == 0)
        pos = [x for x in dt if x > 0]
        mean_dt = sum(pos) / len(pos) if pos else 0.0
        med_dt = statistics.median(pos) if pos else 0.0
        avg_hz = 1.0 / mean_dt if mean_dt else 0.0
        med_hz = 1.0 / med_dt if med_dt else 0.0
        min_gap = min(pos) if pos else 0.0
        max_gap = max(pos) if pos else 0.0
        big = sum(1 for x in pos if med_dt > 0 and x > 5.0 * med_dt)
        rows.append([name, info["type"], len(times), avg_hz, med_hz, min_gap, max_gap, rev, dup, big])
        if rev or big:
            anomalies.append([name, rev, big, max_gap, med_dt])
    with (out / "01_topic_rate_and_gap_statistics.csv").open("w", newline="") as f:
        w = csv.writer(f)
        w.writerow(["topic", "type", "message_count", "avg_frequency_hz", "median_frequency_hz", "min_interval_sec", "max_interval_sec", "timestamp_reverse_count", "duplicate_timestamp_count", "gaps_over_5x_median"])
        w.writerows(rows)
    with (out / "01_timestamp_anomalies.csv").open("w", newline="") as f:
        w = csv.writer(f)
        w.writerow(["topic", "timestamp_reverse_count", "gaps_over_5x_median", "max_gap_sec", "median_gap_sec"])
        w.writerows(anomalies)


def get_topic_samples(bag, topic, sample_count=5):
    conn, topics = sqlite_topic_tables(bag)
    if topic not in topics:
        return []
    tid = topics[topic]["id"]
    rows = conn.execute("select timestamp,length(data) from messages where topic_id=? order by timestamp", (tid,)).fetchall()
    if not rows:
        return []
    idxs = sorted(set(round(i * (len(rows) - 1) / max(sample_count - 1, 1)) for i in range(sample_count)))
    return [(idx, rows[idx][0], rows[idx][1]) for idx in idxs]


def read_known_messages(bag, wanted):
    storage_options = rosbag2_py.StorageOptions(uri=str(bag), storage_id="sqlite3")
    converter_options = rosbag2_py.ConverterOptions(input_serialization_format="cdr", output_serialization_format="cdr")
    reader = rosbag2_py.SequentialReader()
    reader.open(storage_options, converter_options)
    topic_types = {t.name: t.type for t in reader.get_all_topics_and_types()}
    type_cache = {}
    by_topic = defaultdict(list)
    while reader.has_next():
        topic, data, recv_time = reader.read_next()
        if topic not in wanted:
            continue
        if topic not in type_cache:
            type_cache[topic] = get_message(topic_types[topic])
        try:
            msg = deserialize_message(data, type_cache[topic])
        except Exception as exc:
            by_topic[topic].append({"recv_time_ns": recv_time, "deserialize_error": repr(exc)})
            continue
        by_topic[topic].append((recv_time, msg))
    return by_topic, topic_types


def summarize_samples(bag, out):
    known_topics = ["/localization/pose", "/livox/imu", "/usb_cam/left/image_raw",
                    "/mavros/global_position/raw/fix", "/mavros/global_position/raw/gps_vel",
                    "/mavros/global_position/raw/satellites"]
    msgs, topic_types = read_known_messages(bag, set(known_topics))
    sample_rows = []
    frame_rows = []
    for topic in KEY_TOPICS:
        sqlite_samples = get_topic_samples(bag, topic, 5)
        typed = msgs.get(topic, [])
        typed_by_time = [(t, m) for t, m in typed if not isinstance(m, dict)]
        idxs = []
        if typed_by_time:
            idxs = sorted(set(round(i * (len(typed_by_time) - 1) / 4) for i in range(5)))
        if not typed_by_time:
            for label, ts, size in sqlite_samples:
                sample_rows.append([topic, label, ts, "", "", "", "", "", "", size, "serialized_only_or_topic_absent"])
            continue
        for label, idx in zip(["start", "25pct", "50pct", "75pct", "end"], idxs):
            recv_time, msg = typed_by_time[idx]
            header = getattr(msg, "header", None)
            stamp = stamp_to_float(header.stamp) if header else ""
            frame = header.frame_id if header else ""
            details = ""
            if topic == "/localization/pose":
                p = msg.pose.position
                q = msg.pose.orientation
                details = f"pos=({p.x:.6f},{p.y:.6f},{p.z:.6f}); quat=({q.x:.6f},{q.y:.6f},{q.z:.6f},{q.w:.6f})"
            elif topic == "/livox/imu":
                details = f"ang=({msg.angular_velocity.x:.6f},{msg.angular_velocity.y:.6f},{msg.angular_velocity.z:.6f}); lin=({msg.linear_acceleration.x:.6f},{msg.linear_acceleration.y:.6f},{msg.linear_acceleration.z:.6f})"
            elif topic == "/usb_cam/left/image_raw":
                details = f"{msg.width}x{msg.height} {msg.encoding} data={len(msg.data)}"
            elif topic == "/mavros/global_position/raw/fix":
                details = f"lat={msg.latitude:.8f}; lon={msg.longitude:.8f}; alt={msg.altitude:.3f}; status={msg.status.status}"
            elif topic == "/mavros/global_position/raw/gps_vel":
                v = msg.twist.linear
                details = f"linear=({v.x:.6f},{v.y:.6f},{v.z:.6f})"
            elif topic == "/mavros/global_position/raw/satellites":
                details = f"data={msg.data}"
            sample_rows.append([topic, label, recv_time, stamp, frame, topic_types.get(topic, ""), "", "", "", "", details])
            frame_rows.append([topic, label, frame])
    with (out / "01_message_samples.csv").open("w", newline="") as f:
        w = csv.writer(f)
        w.writerow(["topic", "sample", "bag_recv_time_ns", "header_stamp_sec", "frame_id", "type", "width", "height", "point_step", "serialized_size", "details"])
        w.writerows(sample_rows)
    with (out / "01_frame_id_samples.csv").open("w", newline="") as f:
        w = csv.writer(f)
        w.writerow(["topic", "sample", "frame_id"])
        w.writerows(frame_rows)


def localization_metrics(bag, out):
    msgs, _ = read_known_messages(bag, {"/localization/pose"})
    poses = [(t, m) for t, m in msgs.get("/localization/pose", []) if not isinstance(m, dict)]
    rows = []
    reverse = duplicate = invalid = quat_bad = frame_changes = 0
    max_jump = 0.0
    max_yaw_jump = 0.0
    path_len = 0.0
    prev = None
    frame_prev = None
    intervals = []
    jumps = []
    for recv, msg in poses:
        p = msg.pose.position
        q = msg.pose.orientation
        stamp = stamp_to_float(msg.header.stamp)
        yaw = quat_yaw(q)
        finite = all(math.isfinite(v) for v in [p.x, p.y, p.z, q.x, q.y, q.z, q.w])
        qnorm = math.sqrt(q.x*q.x + q.y*q.y + q.z*q.z + q.w*q.w)
        if not finite:
            invalid += 1
        if abs(qnorm - 1.0) > 0.05:
            quat_bad += 1
        if frame_prev is not None and msg.header.frame_id != frame_prev:
            frame_changes += 1
        frame_prev = msg.header.frame_id
        if prev is not None:
            dt = stamp - prev["stamp"]
            if dt < 0:
                reverse += 1
            if dt == 0:
                duplicate += 1
            if dt > 0:
                intervals.append(dt)
            d = math.sqrt((p.x-prev["x"])**2 + (p.y-prev["y"])**2 + (p.z-prev["z"])**2)
            dyaw = abs(angle_delta(prev["yaw"], yaw))
            path_len += d
            max_jump = max(max_jump, d)
            max_yaw_jump = max(max_yaw_jump, dyaw)
            if d > 1.0 or dyaw > 1.0:
                jumps.append([stamp, d, dyaw, p.x, p.y, p.z])
        rows.append([recv, stamp, msg.header.frame_id, p.x, p.y, p.z, q.x, q.y, q.z, q.w, yaw, qnorm])
        prev = {"stamp": stamp, "x": p.x, "y": p.y, "z": p.z, "yaw": yaw}
    duration = rows[-1][1] - rows[0][1] if len(rows) > 1 else 0.0
    rate = (len(rows)-1) / duration if duration > 0 else 0.0
    med_interval = statistics.median(intervals) if intervals else 0.0
    p95_interval = statistics.quantiles(intervals, n=20)[18] if len(intervals) >= 20 else (max(intervals) if intervals else 0.0)
    net = 0.0
    if len(rows) > 1:
        net = math.sqrt((rows[-1][3]-rows[0][3])**2 + (rows[-1][4]-rows[0][4])**2 + (rows[-1][5]-rows[0][5])**2)
    metrics = {
        "topic": "/localization/pose",
        "message_count": len(rows),
        "duration_sec": duration,
        "avg_rate_hz": rate,
        "median_interval_sec": med_interval,
        "p95_interval_sec": p95_interval,
        "max_interval_sec": max(intervals) if intervals else 0.0,
        "timestamp_reverse_count": reverse,
        "duplicate_timestamp_count": duplicate,
        "invalid_value_count": invalid,
        "quaternion_norm_anomaly_count": quat_bad,
        "frame_id_changes": frame_changes,
        "frame_id": rows[0][2] if rows else "",
        "total_path_length_m": path_len,
        "net_displacement_m": net,
        "max_position_jump_m": max_jump,
        "max_yaw_jump_rad": max_yaw_jump,
        "trajectory_completely_static": path_len < 1e-6,
    }
    (out / "04_localization_metrics.json").write_text(json.dumps(metrics, indent=2))
    with (out / "04_localization_samples.csv").open("w", newline="") as f:
        w = csv.writer(f)
        w.writerow(["bag_recv_time_ns", "stamp_sec", "frame_id", "x", "y", "z", "qx", "qy", "qz", "qw", "yaw", "quat_norm"])
        if rows:
            idxs = sorted(set(round(i * (len(rows)-1) / 99) for i in range(100))) if len(rows) > 100 else range(len(rows))
            for idx in idxs:
                w.writerow(rows[idx])
    with (out / "04_localization_jump_events.csv").open("w", newline="") as f:
        w = csv.writer(f)
        w.writerow(["stamp_sec", "position_jump_m", "yaw_jump_rad", "x", "y", "z"])
        w.writerows(jumps)
    with (out / "04_localization_timestamp_gaps.csv").open("w", newline="") as f:
        w = csv.writer(f)
        w.writerow(["interval_sec"])
        for v in intervals:
            if med_interval and v > 5 * med_interval:
                w.writerow([v])
    return metrics


def classify_bag(out):
    inv = list(csv.DictReader((out / "01_topic_inventory.csv").open()))
    counts = {r["topic"]: int(r["message_count"]) for r in inv}
    raw = counts.get("/livox/lidar", 0) > 0 and counts.get("/livox/imu", 0) > 0
    flivo = counts.get("/aft_mapped_to_init", 0) > 0 and (
        counts.get("/cloud_registered", 0) > 0 or counts.get("/Laser_map", 0) > 0
    )
    if raw and flivo:
        cls = "RAW_AND_OUTPUT_COMBINED_BAG"
    elif raw:
        cls = "RAW_SENSOR_BAG"
    elif flivo:
        cls = "FAST_LIVO_OUTPUT_BAG"
    else:
        cls = "INSUFFICIENT_BAG"
    text = [
        f"bag_classification={cls}",
        "primary_validation_mode=raw_reprocess_required_from_bag_contents" if cls == "RAW_SENSOR_BAG" else f"primary_validation_mode={cls}",
        f"raw_reprocess_required={'YES' if raw and not flivo else 'NO'}",
        f"recorded_fast_livo_output_available={'YES' if flivo else 'NO'}",
    ]
    (out / "01_bag_classification.txt").write_text("\n".join(text) + "\n")
    return cls


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--bag", required=True)
    ap.add_argument("--out", required=True)
    args = ap.parse_args()
    bag = pathlib.Path(args.bag)
    out = pathlib.Path(args.out)
    write_inventory(bag, out)
    write_rate_stats(bag, out)
    summarize_samples(bag, out)
    metrics = localization_metrics(bag, out)
    cls = classify_bag(out)
    print(json.dumps({"bag_classification": cls, "localization": metrics}, indent=2))


if __name__ == "__main__":
    main()
