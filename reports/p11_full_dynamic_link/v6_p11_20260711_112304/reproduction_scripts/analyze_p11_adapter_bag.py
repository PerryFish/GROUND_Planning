#!/usr/bin/env python3
import csv
import json
import math
import sqlite3
import sys
from pathlib import Path

import numpy as np
from nav_msgs.msg import OccupancyGrid, Odometry
from rclpy.serialization import deserialize_message
from rosidl_runtime_py.utilities import get_message
from sensor_msgs_py import point_cloud2


def stamp_of(msg):
    h = getattr(msg, "header", None)
    if h is None:
        return None
    return h.stamp.sec + h.stamp.nanosec * 1e-9


def pc_metrics(cur, topic_id, typ, sample_last=False):
    cls = get_message(typ)
    count = cur.execute("select count(*) from messages where topic_id=?", (topic_id,)).fetchone()[0]
    if count == 0:
        return {
            "message_count": 0,
            "nonempty_ratio": 0.0,
            "timestamp_reverse_count": 0,
            "frame_ids": [],
            "final_point_count": 0,
            "bbox": [0, 0, 0, 0, 0, 0],
        }
    nonempty = 0
    reverse = 0
    prev = None
    frames = set()
    final_points = 0
    bbox = None
    rows = cur.execute("select timestamp,data from messages where topic_id=? order by timestamp", (topic_id,))
    for _ts, data in rows:
        msg = deserialize_message(data, cls)
        st = stamp_of(msg)
        if st is not None:
            if prev is not None and st < prev:
                reverse += 1
            prev = st
        frames.add(msg.header.frame_id)
        n = int(msg.width * msg.height)
        if n > 0:
            nonempty += 1
        final_points = n
        if sample_last:
            try:
                arr = point_cloud2.read_points_numpy(msg, field_names=("x", "y", "z"), skip_nans=True)
                xyz = np.asarray(arr, dtype=np.float32).reshape(-1, 3)
                xyz = xyz[np.isfinite(xyz).all(axis=1)]
                if xyz.size:
                    mn = xyz.min(axis=0)
                    mx = xyz.max(axis=0)
                    bbox = [float(mn[0]), float(mn[1]), float(mn[2]), float(mx[0]), float(mx[1]), float(mx[2])]
            except Exception:
                pass
    return {
        "message_count": count,
        "nonempty_ratio": nonempty / count if count else 0.0,
        "timestamp_reverse_count": reverse,
        "frame_ids": sorted(frames),
        "final_point_count": final_points,
        "bbox": bbox or [0, 0, 0, 0, 0, 0],
    }


def odom_metrics(cur, topic_id, typ):
    cls = get_message(typ)
    count = cur.execute("select count(*) from messages where topic_id=?", (topic_id,)).fetchone()[0]
    invalid = 0
    reverse = 0
    prev_t = None
    first_t = None
    last_t = None
    for _ts, data in cur.execute("select timestamp,data from messages where topic_id=? order by timestamp", (topic_id,)):
        msg = deserialize_message(data, cls)
        st = stamp_of(msg)
        if first_t is None:
            first_t = st
        last_t = st
        p = msg.pose.pose.position
        q = msg.pose.pose.orientation
        vals = [p.x, p.y, p.z, q.x, q.y, q.z, q.w]
        if not all(math.isfinite(v) for v in vals):
            invalid += 1
        if prev_t is not None and st is not None and st < prev_t:
            reverse += 1
        prev_t = st
    return {
        "message_count": count,
        "invalid_count": invalid,
        "timestamp_reverse_count": reverse,
        "duration_sec": (last_t - first_t) if first_t is not None and last_t is not None else 0.0,
    }


def map_metrics(cur, topic_id, typ):
    cls = get_message(typ)
    count = cur.execute("select count(*) from messages where topic_id=?", (topic_id,)).fetchone()[0]
    last = None
    first_t = None
    last_t = None
    reverse = 0
    prev = None
    for _ts, data in cur.execute("select timestamp,data from messages where topic_id=? order by timestamp", (topic_id,)):
        msg = deserialize_message(data, cls)
        st = stamp_of(msg)
        if first_t is None:
            first_t = st
        last_t = st
        if prev is not None and st is not None and st < prev:
            reverse += 1
        prev = st
        last = msg
    if last is None:
        return {"message_count": 0}
    data = np.array(last.data, dtype=np.int16)
    total = int(data.size)
    return {
        "message_count": count,
        "duration_sec": (last_t - first_t) if first_t is not None and last_t is not None else 0.0,
        "timestamp_reverse_count": reverse,
        "resolution": float(last.info.resolution),
        "width": int(last.info.width),
        "height": int(last.info.height),
        "unknown_ratio": float(np.sum(data < 0) / total),
        "free_ratio": float(np.sum(data == 0) / total),
        "occupied_ratio": float(np.sum(data > 0) / total),
    }


def main():
    bag = Path(sys.argv[1])
    out = Path(sys.argv[2])
    out.mkdir(parents=True, exist_ok=True)
    db = next(bag.glob("*.db3"))
    con = sqlite3.connect(str(db))
    cur = con.cursor()
    topics = {name: (tid, typ) for tid, name, typ, _fmt, _qos in cur.execute("select id,name,type,serialization_format,offered_qos_profiles from topics")}
    counts = {}
    durations = {}
    for name, (tid, typ) in topics.items():
        c = cur.execute("select count(*), min(timestamp), max(timestamp) from messages where topic_id=?", (tid,)).fetchone()
        counts[name] = int(c[0])
        durations[name] = (int(c[2]) - int(c[1])) / 1e9 if c[1] is not None and c[2] is not None else 0.0
    with open(out / "02_topic_counts.csv", "w", newline="") as f:
        w = csv.writer(f)
        w.writerow(["topic", "type", "count", "duration_sec"])
        for name in sorted(topics):
            w.writerow([name, topics[name][1], counts[name], durations[name]])
    input_aft = 4119
    input_cloud = 4119
    metrics = {
        "counts": counts,
        "durations": durations,
        "adapter_output_duration_sec": max(durations.values()) if durations else 0.0,
        "ground_odom": odom_metrics(cur, *topics["/ground/odom"]) if "/ground/odom" in topics else {"message_count": 0},
        "odom": odom_metrics(cur, *topics["/odom"]) if "/odom" in topics else {"message_count": 0},
        "laser_map": pc_metrics(cur, *topics["/Laser_map"], sample_last=True) if "/Laser_map" in topics else {"message_count": 0},
        "validation_laser_map": pc_metrics(cur, *topics["/validation/fast_livo/laser_map"], sample_last=True) if "/validation/fast_livo/laser_map" in topics else {"message_count": 0},
        "local_registered": pc_metrics(cur, *topics["/bimodal/map_3d/local_registered"]) if "/bimodal/map_3d/local_registered" in topics else {"message_count": 0},
        "global_map3d": pc_metrics(cur, *topics["/bimodal/map_3d/pointcloud"], sample_last=True) if "/bimodal/map_3d/pointcloud" in topics else {"message_count": 0},
        "map": map_metrics(cur, *topics["/map"]) if "/map" in topics else {"message_count": 0},
        "ground_map_2d": map_metrics(cur, *topics["/ground/map_2d"]) if "/ground/map_2d" in topics else {"message_count": 0},
    }
    metrics["ground_odom_coverage_ratio"] = metrics["ground_odom"]["message_count"] / input_aft
    metrics["local_registered_coverage_ratio"] = metrics["local_registered"]["message_count"] / input_cloud
    metrics["adapter_duration_coverage_ratio"] = metrics["adapter_output_duration_sec"] / 425.012500481
    (out / "02_adapter_metrics.json").write_text(json.dumps(metrics, indent=2))
    with open(out / "02_duration_coverage.csv", "w", newline="") as f:
        w = csv.writer(f)
        w.writerow(["metric", "value"])
        w.writerow(["adapter_output_duration_sec", metrics["adapter_output_duration_sec"]])
        w.writerow(["adapter_duration_coverage_ratio", metrics["adapter_duration_coverage_ratio"]])
        w.writerow(["ground_odom_coverage_ratio", metrics["ground_odom_coverage_ratio"]])
        w.writerow(["local_registered_coverage_ratio", metrics["local_registered_coverage_ratio"]])
    (out / "02_ground_odom_metrics.json").write_text(json.dumps(metrics["ground_odom"], indent=2))
    with open(out / "02_map3d_metrics.csv", "w", newline="") as f:
        w = csv.writer(f)
        w.writerow(["topic", "message_count", "nonempty_ratio", "final_point_count", "frame_ids", "bbox"])
        for topic, key in [("/Laser_map", "laser_map"), ("/validation/fast_livo/laser_map", "validation_laser_map"), ("/bimodal/map_3d/local_registered", "local_registered"), ("/bimodal/map_3d/pointcloud", "global_map3d")]:
            m = metrics[key]
            w.writerow([topic, m.get("message_count"), m.get("nonempty_ratio"), m.get("final_point_count"), ";".join(m.get("frame_ids", [])), m.get("bbox")])
    print(json.dumps(metrics, indent=2))


if __name__ == "__main__":
    main()
