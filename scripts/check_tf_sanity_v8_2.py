#!/usr/bin/env python3
import argparse
import json
import math
import sys
import time


def quat_to_rpy_deg(q):
    x, y, z, w = float(q.x), float(q.y), float(q.z), float(q.w)
    roll = math.atan2(2 * (w * x + y * z), 1 - 2 * (x * x + y * y))
    sinp = max(-1.0, min(1.0, 2 * (w * y - z * x)))
    pitch = math.asin(sinp)
    yaw = math.atan2(2 * (w * z + x * y), 1 - 2 * (y * y + z * z))
    return math.degrees(roll), math.degrees(pitch), math.degrees(yaw)


def write_outputs(args, data):
    with open(args.output_json, "w", encoding="utf-8") as f:
        f.write(json.dumps(data, ensure_ascii=False, sort_keys=True, indent=2) + "\n")
    with open(args.output_md, "w", encoding="utf-8") as f:
        f.write("# TF Sanity V8.2\n\n")
        for k, v in data.items():
            f.write(f"{k}={v}\n")
    print(json.dumps(data, ensure_ascii=False, sort_keys=True))


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--parent", default=None)
    parser.add_argument("--child", default=None)
    parser.add_argument("--check", action="append", default=[])
    parser.add_argument("--duration-sec", type=float, default=20.0)
    parser.add_argument("--max-z-abs", type=float, default=0.25)
    parser.add_argument("--max-roll-abs-deg", type=float, default=5.0)
    parser.add_argument("--max-pitch-abs-deg", type=float, default=5.0)
    parser.add_argument("--max-xy-abs", type=float, default=20.0)
    parser.add_argument("--output-json", required=True)
    parser.add_argument("--output-md", required=True)
    args = parser.parse_args()

    checks = list(args.check)
    if args.parent and args.child:
        checks.append(f"{args.parent}:{args.child}")
    if not checks:
        checks = ["map:odom"]

    try:
        import rclpy
        from rclpy.node import Node
        from rclpy.duration import Duration
        from rclpy.time import Time
        import tf2_ros
    except Exception as exc:
        data = {"status": "FAIL", "reason": "IMPORT_FAILED:%s" % exc, "checks": checks}
        write_outputs(args, data)
        return 2

    class NodeImpl(Node):
        def __init__(self):
            super().__init__("ground_explore_v8_2_tf_sanity")
            self.buffer = tf2_ros.Buffer()
            self.listener = tf2_ros.TransformListener(self.buffer, self)

    rclpy.init(args=None)
    node = NodeImpl()
    deadline = time.time() + args.duration_sec
    results = {}
    samples = {c: [] for c in checks}
    while time.time() < deadline:
        rclpy.spin_once(node, timeout_sec=0.1)
        for c in checks:
            parent, child = c.split(":", 1)
            try:
                tf = node.buffer.lookup_transform(parent, child, Time(), timeout=Duration(seconds=0.2))
                tr = tf.transform.translation
                rr, pp, yy = quat_to_rpy_deg(tf.transform.rotation)
                sample = {
                    "x": float(tr.x),
                    "y": float(tr.y),
                    "z": float(tr.z),
                    "roll_deg": rr,
                    "pitch_deg": pp,
                    "yaw_deg": yy,
                }
                samples[c].append(sample)
            except Exception:
                pass
        if all(len(samples[c]) >= 3 for c in checks):
            break
    overall = "PASS"
    reason = "TF transform is available and sane"
    for c in checks:
        arr = samples[c]
        if len(arr) < 3:
            results[c] = {"status": "FAIL", "sample_count": len(arr), "reason": "INSUFFICIENT_STABLE_SAMPLES"}
            overall = "FAIL"
            reason = "One or more transforms did not produce enough stable samples"
            continue
        latest = arr[-1]
        sane = (
            abs(latest["x"]) <= args.max_xy_abs and
            abs(latest["y"]) <= args.max_xy_abs and
            abs(latest["z"]) <= args.max_z_abs and
            abs(latest["roll_deg"]) <= args.max_roll_abs_deg and
            abs(latest["pitch_deg"]) <= args.max_pitch_abs_deg
        )
        if not sane:
            overall = "FAIL"
            reason = "One or more transforms exceeded sanity limits"
        results[c] = {
            "status": "PASS" if sane else "FAIL",
            "sample_count": len(arr),
            "latest": latest,
            "reason": "TF transform is available and sane" if sane else "TF transform exceeded sanity limits",
        }
    first = checks[0]
    latest = results.get(first, {}).get("latest", {})
    data = {
        "status": overall,
        "parent": first.split(":", 1)[0],
        "child": first.split(":", 1)[1],
        "sample_count": results.get(first, {}).get("sample_count", 0),
        "latest": latest,
        "reason": reason,
        "checks": results,
    }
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
        output_json = "/tmp/tf_sanity_v8_2_error.json"
        output_md = "/tmp/tf_sanity_v8_2_error.md"
        if "--output-json" in sys.argv:
            try:
                output_json = sys.argv[sys.argv.index("--output-json") + 1]
            except Exception:
                pass
        if "--output-md" in sys.argv:
            try:
                output_md = sys.argv[sys.argv.index("--output-md") + 1]
            except Exception:
                pass
        class Args:
            pass
        a = Args()
        a.output_json = output_json
        a.output_md = output_md
        write_outputs(a, {"status": "FAIL", "reason": "UNHANDLED_ERROR:%s" % exc})
        sys.exit(2)
