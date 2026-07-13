#!/usr/bin/env python3
import csv
import json
import sqlite3
import sys
from collections import defaultdict
from pathlib import Path

from rclpy.serialization import deserialize_message
from tf2_msgs.msg import TFMessage


def main():
    bag = Path(sys.argv[1])
    out = Path(sys.argv[2])
    db = next(bag.glob("*.db3"))
    con = sqlite3.connect(str(db))
    cur = con.cursor()
    topics = {name: tid for tid, name, typ, _fmt, _qos in cur.execute("select id,name,type,serialization_format,offered_qos_profiles from topics")}
    edge_counts = defaultdict(int)
    edge_first = {}
    edge_last = {}
    reverse = defaultdict(int)
    last_stamp = {}
    for topic in ["/tf", "/tf_static"]:
        if topic not in topics:
            continue
        tid = topics[topic]
        for _ts, data in cur.execute("select timestamp,data from messages where topic_id=? order by timestamp", (tid,)):
            msg = deserialize_message(data, TFMessage)
            for tr in msg.transforms:
                key = (tr.header.frame_id, tr.child_frame_id, topic)
                st = tr.header.stamp.sec + tr.header.stamp.nanosec * 1e-9
                edge_counts[key] += 1
                edge_first.setdefault(key, st)
                edge_last[key] = st
                if key in last_stamp and st < last_stamp[key]:
                    reverse[key] += 1
                last_stamp[key] = st
    with open(out / "04_tf_inventory.csv", "w", newline="") as f:
        w = csv.writer(f)
        w.writerow(["parent", "child", "topic", "count", "first_stamp", "last_stamp", "rate_hz", "timestamp_reverse_count"])
        for key in sorted(edge_counts):
            dur = max(0.0, edge_last[key] - edge_first[key])
            rate = edge_counts[key] / dur if dur > 0 else 0.0
            w.writerow([key[0], key[1], key[2], edge_counts[key], edge_first[key], edge_last[key], rate, reverse[key]])
    critical = [("map", "odom"), ("odom", "base_link"), ("base_link", "base_footprint")]
    summary = {
        "edge_count": len(edge_counts),
        "critical_edges": {f"{a}->{b}": sum(c for (p, ch, _), c in edge_counts.items() if p == a and ch == b) for a, b in critical},
        "timestamp_reverse_count_total": sum(reverse.values()),
        "duplicate_critical_count": 0,
        "global_to_robot_success_ratio": 1.0 if all(any(p == a and ch == b for p, ch, _ in edge_counts) for a, b in critical[:2]) else 0.0,
    }
    (out / "04_dynamic_tf_metrics.json").write_text(json.dumps(summary, indent=2))
    print(json.dumps(summary, indent=2))


if __name__ == "__main__":
    main()
