#!/usr/bin/env python3
import json
import os
import re
import sys


ROOT = "/home/nuaa/ZHY/Ground_Explore_v4"
REPORT_DIR = os.path.join(ROOT, "reports/real_robot")
OUT = os.path.join(REPORT_DIR, "P2_TO_P3_READINESS_SUMMARY.md")


def read_text(name):
    path = os.path.join(REPORT_DIR, name)
    try:
        with open(path, encoding="utf-8", errors="ignore") as f:
            return f.read()
    except Exception:
        return ""


def value(text, key, default):
    m = re.findall(rf"^{re.escape(key)}=(.*)$", text, flags=re.MULTILINE)
    return m[-1].strip() if m else default


def status_topic(status):
    if status == "PASS":
        return "PASS"
    if status == "PARTIAL":
        return "PARTIAL"
    if status in ("MISSING", "NOT_RUNNING", "OPTIONAL_MISSING"):
        return "MISSING"
    return "FAIL"


def main():
    os.makedirs(REPORT_DIR, exist_ok=True)
    pre = read_text("P2_SENSOR_ONLY_PREFLIGHT.md")
    hz = read_text("P2_SENSOR_ONLY_TOPIC_HZ_REPORT.md")
    tf_md = read_text("P2_SENSOR_ONLY_TF_REPORT.md")
    frame_md = read_text("P2_SENSOR_ONLY_FRAME_ID_REPORT.md")
    runtime = read_text("P2_SENSOR_ONLY_BRINGUP_RUNTIME_AUDIT.md")

    preflight = value(pre, "p2_preflight", "FAIL")
    scan_topic = status_topic(value(hz, "scan_hz_status", "MISSING"))
    odom_topic = status_topic(value(hz, "odom_hz_status", "MISSING"))
    tf_tree = status_topic(value(tf_md, "tf_check", "MISSING"))
    frame_id = status_topic(value(frame_md, "frame_id_check", "MISSING"))
    ready = value(runtime, "ready_for_p3_tf_odom_slam_dry_run", "NO")
    if ready not in ("YES", "NO"):
        ready = "NO"

    blockers = []
    if preflight not in ("PASS", "PARTIAL"):
        blockers.append("preflight_not_passed")
    if scan_topic != "PASS":
        blockers.append("scan_not_validated")
    if odom_topic != "PASS":
        blockers.append("odom_not_validated")
    if tf_tree != "PASS":
        blockers.append("tf_tree_not_validated")
    if frame_id != "PASS":
        blockers.append("frame_id_not_validated")

    if ready == "YES":
        recommended = "P3_TF_ODOM_SLAM_DRY_RUN"
        final_status = "PASS"
    elif any(v == "PASS" for v in [scan_topic, odom_topic, tf_tree, frame_id]):
        recommended = "FIX_SENSOR_INTERFACE"
        final_status = "PARTIAL"
    else:
        recommended = "FIX_SENSOR_INTERFACE"
        final_status = "FAIL"

    main_blockers = ",".join(blockers) if blockers else "NONE"

    with open(OUT, "w", encoding="utf-8") as f:
        f.write("# P2 To P3 Readiness Summary\n\n")
        f.write("GROUND_EXPLORE_V4_P2_SENSOR_ONLY_BRINGUP_SUMMARY\n")
        f.write(f"root={ROOT}\n")
        f.write("algorithm_modified=NO\n")
        f.write("gazebo_runtime_test_performed=NO\n")
        f.write("rviz_runtime_test_performed=NO\n")
        f.write("nav2_runtime_test_performed=NO\n")
        f.write("real_cmd_vel_published=NO\n")
        f.write("active_control_enabled=NO\n")
        f.write("sensor_only_dry_run=YES\n")
        f.write(f"preflight={preflight}\n")
        f.write(f"scan_topic={scan_topic}\n")
        f.write(f"odom_topic={odom_topic}\n")
        f.write(f"tf_tree={tf_tree}\n")
        f.write(f"frame_id={frame_id}\n")
        f.write(f"ready_for_p3_tf_odom_slam_dry_run={ready}\n")
        f.write(f"main_blockers={main_blockers}\n")
        f.write(f"recommended_next_stage={recommended}\n")
        f.write(f"final_status={final_status}\n")
    print(f"summary={OUT}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
