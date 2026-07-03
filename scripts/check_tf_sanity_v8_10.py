#!/usr/bin/env python3
import argparse
import json
import math
import os
import sys
import time


def q_to_rpy(q):
    x, y, z, w = float(q.x), float(q.y), float(q.z), float(q.w)
    r = math.atan2(2 * (w * x + y * z), 1 - 2 * (x * x + y * y))
    s = max(-1.0, min(1.0, 2 * (w * y - z * x)))
    p = math.asin(s)
    yy = math.atan2(2 * (w * z + x * y), 1 - 2 * (y * y + z * z))
    return math.degrees(r), math.degrees(p), math.degrees(yy)


def write_outputs(args, data):
    with open(args.output_json, "w", encoding="utf-8") as f:
        f.write(json.dumps(data, indent=2, sort_keys=True) + "\n")
    with open(args.output_md, "w", encoding="utf-8") as f:
        f.write("# TF Sanity V8.10\n\n")
        f.write(json.dumps(data, indent=2, sort_keys=True))
        f.write("\n")
    print(json.dumps(data, sort_keys=True))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--check", action="append", default=[])
    ap.add_argument("--duration-sec", type=float, default=20.0)
    ap.add_argument("--min-success-count", type=int, default=3)
    ap.add_argument("--max-z-abs", type=float, default=0.25)
    ap.add_argument("--max-roll-abs-deg", type=float, default=5.0)
    ap.add_argument("--max-pitch-abs-deg", type=float, default=5.0)
    ap.add_argument("--max-xy-abs", type=float, default=20.0)
    ap.add_argument("--output-json", required=True)
    ap.add_argument("--output-md", required=True)
    args = ap.parse_args()
    checks = args.check or ["map:odom"]
    ros_domain_id = os.environ.get("ROS_DOMAIN_ID", "")
    ground_domain_id = os.environ.get("GROUND_EXPLORE_ROS_DOMAIN_ID", "")
    if ground_domain_id and ros_domain_id != ground_domain_id:
        write_outputs(
            args,
            {
                "overall_status": "FAIL",
                "reason": "DOMAIN_CONTRACT_VIOLATION",
                "ros_domain_id": ros_domain_id or "UNKNOWN",
                "ground_explore_ros_domain_id": ground_domain_id,
                "checks": {},
            },
        )
        return 10

    try:
        import rclpy
        from rclpy.duration import Duration
        from rclpy.node import Node
        from rclpy.time import Time
        import tf2_ros
    except Exception as exc:
        write_outputs(args, {"overall_status": "FAIL", "reason": f"IMPORT_FAILED:{exc}", "checks": {}})
        return 2

    class TfNode(Node):
        def __init__(self):
            super().__init__("ground_explore_v8_10_tf_sanity")
            self.buffer = tf2_ros.Buffer()
            self.listener = tf2_ros.TransformListener(self.buffer, self)

    rclpy.init(args=None)
    node = TfNode()
    samples = {c: [] for c in checks}
    end = time.time() + args.duration_sec
    while time.time() < end:
        rclpy.spin_once(node, timeout_sec=0.1)
        for item in checks:
            if ":" not in item:
                continue
            parent, child = item.split(":", 1)
            try:
                tf = node.buffer.lookup_transform(parent, child, Time(), timeout=Duration(seconds=0.2))
                t = tf.transform.translation
                roll, pitch, yaw = q_to_rpy(tf.transform.rotation)
                samples[item].append(
                    {
                        "x": float(t.x),
                        "y": float(t.y),
                        "z": float(t.z),
                        "roll_deg": roll,
                        "pitch_deg": pitch,
                        "yaw_deg": yaw,
                    }
                )
            except Exception:
                pass
        if all(len(samples[c]) >= args.min_success_count for c in checks):
            break

    out = {}
    overall = "PASS"
    for item, arr in samples.items():
        if len(arr) < args.min_success_count:
            out[item] = {"status": "FAIL", "sample_count": len(arr), "reason": "INSUFFICIENT_SAMPLES"}
            overall = "FAIL"
            continue
        latest = arr[-1]
        sane = (
            abs(latest["x"]) <= args.max_xy_abs
            and abs(latest["y"]) <= args.max_xy_abs
            and abs(latest["z"]) <= args.max_z_abs
            and abs(latest["roll_deg"]) <= args.max_roll_abs_deg
            and abs(latest["pitch_deg"]) <= args.max_pitch_abs_deg
        )
        out[item] = {**latest, "status": "PASS" if sane else "FAIL", "sample_count": len(arr)}
        if not sane:
            overall = "FAIL"
    data = {"overall_status": overall, "checks": out}
    write_outputs(args, data)
    node.destroy_node()
    rclpy.shutdown()
    return 0 if overall == "PASS" else 10


if __name__ == "__main__":
    try:
        sys.exit(main())
    except SystemExit:
        raise
    except Exception as exc:
        class Args:
            output_json = "/tmp/tf_sanity_v8_10_error.json"
            output_md = "/tmp/tf_sanity_v8_10_error.md"

        args = Args()
        if "--output-json" in sys.argv:
            args.output_json = sys.argv[sys.argv.index("--output-json") + 1]
        if "--output-md" in sys.argv:
            args.output_md = sys.argv[sys.argv.index("--output-md") + 1]
        write_outputs(args, {"overall_status": "FAIL", "reason": f"UNHANDLED_ERROR:{exc}", "checks": {}})
        sys.exit(2)
