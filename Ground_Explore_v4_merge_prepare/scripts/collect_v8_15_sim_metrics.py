#!/usr/bin/env python3
import argparse
import csv
import glob
import json
import os
from datetime import datetime


ROOT_DEFAULT = "/home/nuaa/ZHY/Ground_Explore_v4"
FIELDS = [
    "root",
    "log_dir",
    "stable_entrypoint",
    "algorithm_modified",
    "gazebo_started_once",
    "rviz_started",
    "rviz_mode",
    "rviz_restart_count",
    "rviz_final_alive",
    "stable_lock",
    "selected_pose",
    "slam_started",
    "map_odom_ready",
    "nav2_ready",
    "manual_goal_test",
    "manual_odom_distance_m",
    "explore_lite_started",
    "frontier_or_goal_count",
    "path_count",
    "cmd_vel_nonzero_count",
    "explore_odom_distance_m",
    "explore_execution_result",
    "explore_completion_reason",
    "path_without_cmd_vel_events",
    "cmd_vel_without_odom_events",
    "return_home_attempted",
    "return_home_result",
    "distance_to_home_start",
    "distance_to_home_end",
    "final_visual_hold_started",
    "interrupted",
    "final_status",
    "visual_evidence_collected",
    "screenshot_status",
    "package_created",
    "validation_result",
    "failure_class",
]


def read_kv(path):
    data = {}
    if not path or not os.path.exists(path):
        return data
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            for raw in f:
                line = raw.strip()
                if not line or line.startswith("#") or "=" not in line:
                    continue
                k, v = line.split("=", 1)
                if k:
                    data[k.strip()] = v.strip()
    except OSError:
        pass
    return data


def read_json(path):
    if not path or not os.path.exists(path):
        return {}
    try:
        with open(path, encoding="utf-8") as f:
            return json.load(f)
    except Exception:
        return {}


def first_existing(paths):
    for path in paths:
        if path and os.path.exists(path):
            return path
    return ""


def as_str(value, default="UNKNOWN"):
    if value is None or value == "":
        return default
    if isinstance(value, bool):
        return "YES" if value else "NO"
    return str(value)


def get_num(data, key, default="UNKNOWN"):
    value = data.get(key, default)
    return as_str(value, default)


def to_float(value):
    try:
        return float(value)
    except Exception:
        return None


def to_int(value):
    try:
        return int(float(value))
    except Exception:
        return None


def locate_stable_run_dir(root, log_dir):
    p = os.path.join(log_dir, "stable_run_dir.txt")
    if os.path.exists(p):
        with open(p, encoding="utf-8", errors="replace") as f:
            value = f.read().strip()
        if value and value != "UNKNOWN" and os.path.isdir(value):
            return value
    latest = os.path.join(root, "test-log", "latest")
    if os.path.islink(latest):
        value = os.path.realpath(latest)
        if value != log_dir and os.path.isdir(value):
            return value
    candidates = sorted(glob.glob(os.path.join(root, "test-log", "*persistent_interactive_rviz_return_home_v8_14*")))
    return candidates[-1] if candidates else ""


def locate_summary(stable_dir):
    if not stable_dir:
        return ""
    paths = sorted(glob.glob(os.path.join(stable_dir, "*FINAL_SUMMARY.md")))
    return paths[-1] if paths else ""


def validation(metrics):
    failures = []
    partials = []

    def need(key, good):
        if metrics.get(key) not in good:
            failures.append(f"{key}={metrics.get(key, 'UNKNOWN')}")

    need("gazebo_started_once", {"YES"})
    need("rviz_started", {"YES"})
    need("stable_lock", {"PASS"})
    need("slam_started", {"YES"})
    need("map_odom_ready", {"PASS"})
    if metrics.get("nav2_ready") not in {"PASS", "PARTIAL"}:
        failures.append(f"nav2_ready={metrics.get('nav2_ready', 'UNKNOWN')}")
    if metrics.get("manual_goal_test") not in {"PASS", "PARTIAL", "PARTIAL_MOTION_PASS"}:
        failures.append(f"manual_goal_test={metrics.get('manual_goal_test', 'UNKNOWN')}")
    need("explore_lite_started", {"YES"})

    path_count = to_int(metrics.get("path_count"))
    cmd_count = to_int(metrics.get("cmd_vel_nonzero_count"))
    explore_dist = to_float(metrics.get("explore_odom_distance_m"))
    path_no_cmd = to_int(metrics.get("path_without_cmd_vel_events"))
    cmd_no_odom = to_int(metrics.get("cmd_vel_without_odom_events"))
    rviz_restarts = to_int(metrics.get("rviz_restart_count"))

    if path_count is None or path_count <= 0:
        failures.append(f"path_count={metrics.get('path_count', 'UNKNOWN')}")
    if cmd_count is None or cmd_count <= 0:
        failures.append(f"cmd_vel_nonzero_count={metrics.get('cmd_vel_nonzero_count', 'UNKNOWN')}")
    if explore_dist is None or explore_dist < 2.0:
        failures.append(f"explore_odom_distance_m={metrics.get('explore_odom_distance_m', 'UNKNOWN')}")
    if path_no_cmd is not None and path_no_cmd > 3:
        partials.append(f"path_without_cmd_vel_events={path_no_cmd}")
    if cmd_no_odom is not None and cmd_no_odom > 3:
        partials.append(f"cmd_vel_without_odom_events={cmd_no_odom}")
    if rviz_restarts is not None and rviz_restarts > 5:
        failures.append(f"rviz_restart_count={rviz_restarts}")

    need("return_home_attempted", {"YES"})
    if metrics.get("return_home_result") not in {"PASS", "PARTIAL"}:
        partials.append(f"return_home_result={metrics.get('return_home_result', 'UNKNOWN')}")
    if metrics.get("screenshot_status") in {"FAILED_NONFATAL", "NOT_AVAILABLE"}:
        partials.append(f"screenshot_status={metrics.get('screenshot_status')}")
    if metrics.get("package_created") not in {"YES", "UNKNOWN"}:
        failures.append(f"package_created={metrics.get('package_created')}")

    if failures:
        return "FAIL", ";".join(failures)
    if partials:
        return "PARTIAL", ";".join(partials)
    return "PASS", "NONE"


def write_outputs(root, log_dir, metrics):
    reports = os.path.join(root, "reports")
    os.makedirs(reports, exist_ok=True)
    os.makedirs(log_dir, exist_ok=True)
    generated = datetime.now().astimezone().isoformat(timespec="seconds")

    json_path = os.path.join(log_dir, "V8_15_SIM_VALIDATION_METRICS.json")
    csv_path = os.path.join(log_dir, "V8_15_SIM_VALIDATION_METRICS.csv")
    with open(json_path, "w", encoding="utf-8") as f:
        json.dump(metrics, f, indent=2, sort_keys=True)
        f.write("\n")
    with open(csv_path, "w", newline="", encoding="utf-8") as f:
        writer = csv.writer(f)
        writer.writerow(["key", "value"])
        for key in FIELDS:
            writer.writerow([key, metrics.get(key, "UNKNOWN")])

    metrics_md = os.path.join(reports, "V8_15_SIM_VALIDATION_METRICS.md")
    with open(metrics_md, "w", encoding="utf-8") as f:
        f.write("# V8.15 Simulation Validation Metrics\n\n")
        f.write(f"generated_at={generated}\n\n")
        f.write("GROUND_EXPLORE_V4_V8_15_SIM_VALIDATION_METRICS\n")
        for key in [
            "root", "log_dir", "stable_entrypoint", "algorithm_modified",
            "gazebo_started_once", "rviz_started", "rviz_mode", "rviz_restart_count",
            "stable_lock", "slam_started", "map_odom_ready", "nav2_ready",
            "manual_goal_test", "manual_odom_distance_m", "explore_lite_started",
            "frontier_or_goal_count", "path_count", "cmd_vel_nonzero_count",
            "explore_odom_distance_m", "explore_execution_result",
            "explore_completion_reason", "return_home_attempted", "return_home_result",
            "distance_to_home_end", "validation_result", "failure_class",
        ]:
            f.write(f"{key}={metrics.get(key, 'UNKNOWN')}\n")

    summary_md = os.path.join(reports, "V8_15_SIM_VALIDATION_SUMMARY.md")
    rviz_infinite = "YES" if (to_int(metrics.get("rviz_restart_count")) or 0) > 5 else "NO"
    findings = metrics.get("failure_class", "NONE")
    with open(summary_md, "w", encoding="utf-8") as f:
        f.write("# V8.15 Simulation Validation Summary\n\n")
        f.write(f"generated_at={generated}\n\n")
        f.write("GROUND_EXPLORE_V4_V8_15_SIM_VALIDATION_AND_VISUAL_EVIDENCE_SUMMARY\n")
        f.write(f"root={root}\n")
        f.write("algorithm_modified=NO\n")
        f.write("real_robot_connected=NO\n")
        f.write("real_cmd_vel_published=NO\n")
        f.write(f"simulation_validation_performed={metrics.get('simulation_validation_performed', 'YES')}\n")
        f.write(f"stable_entrypoint={metrics.get('stable_entrypoint', 'UNKNOWN')}\n")
        f.write(f"log_dir={log_dir}\n")
        for key in [
            "gazebo_started_once", "rviz_started", "stable_lock", "slam_started",
            "map_odom_ready", "nav2_ready", "manual_goal_test", "explore_lite_started",
            "frontier_or_goal_count", "path_count", "cmd_vel_nonzero_count",
            "explore_odom_distance_m", "explore_execution_result",
            "explore_completion_reason", "return_home_attempted", "return_home_result",
            "distance_to_home_end",
        ]:
            f.write(f"{key}={metrics.get(key, 'UNKNOWN')}\n")
        f.write(f"rviz_interactive={metrics.get('rviz_interactive', 'UNKNOWN')}\n")
        f.write(f"rviz_infinite_respawn_detected={rviz_infinite}\n")
        f.write(f"visual_evidence_collected={metrics.get('visual_evidence_collected', 'UNKNOWN')}\n")
        f.write(f"screenshot_status={metrics.get('screenshot_status', 'UNKNOWN')}\n")
        f.write(f"package_created={metrics.get('package_created', 'UNKNOWN')}\n")
        f.write(f"debug_package={root}/latest_v8_15_sim_validation_evidence_package.tar.gz\n")
        f.write(f"validation_result={metrics.get('validation_result', 'FAIL')}\n")
        f.write(f"main_findings={findings}\n")
        f.write("recommended_next_stage=FREEZE_SIM_BASELINE_OR_OPTIONAL_PARAMETER_TUNING\n")
        f.write(f"final_status={metrics.get('validation_result', 'FAIL')}\n")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--root", default=ROOT_DEFAULT)
    ap.add_argument("--log-dir", required=True)
    args = ap.parse_args()
    root = os.path.abspath(args.root)
    log_dir = os.path.realpath(os.path.abspath(args.log_dir))

    stable_entrypoint_file = os.path.join(log_dir, "selected_stable_entrypoint.txt")
    stable_entrypoint = "UNKNOWN"
    if os.path.exists(stable_entrypoint_file):
        with open(stable_entrypoint_file, encoding="utf-8", errors="replace") as f:
            stable_entrypoint = f.read().strip() or "UNKNOWN"

    stable_dir = locate_stable_run_dir(root, log_dir)
    summary = read_kv(locate_summary(stable_dir))
    runtime_status = read_kv(os.path.join(log_dir, "v8_15_runtime_status.env"))
    visual = read_kv(os.path.join(root, "reports", "V8_15_SIM_VALIDATION_VISUAL_EVIDENCE.md"))
    package = read_kv(os.path.join(log_dir, "V8_15_SIM_VALIDATION_PACKAGE_SUMMARY.md"))
    watchdog = read_json(first_existing([
        os.path.join(stable_dir, "explore_execution_watchdog_v8_14.json"),
        os.path.join(stable_dir, "explore_execution_watchdog_v8_14_1.json"),
    ]))
    manual = read_json(first_existing([
        os.path.join(stable_dir, "manual_goal_v8_14_result.json"),
        os.path.join(stable_dir, "manual_goal_v8_14_1_result.json"),
    ]))
    return_home = read_json(first_existing([
        os.path.join(stable_dir, "return_home_v8_14.json"),
        os.path.join(stable_dir, "return_home_v8_14_1.json"),
    ]))

    metrics = {key: "UNKNOWN" for key in FIELDS}
    metrics.update({
        "root": root,
        "log_dir": log_dir,
        "stable_entrypoint": stable_entrypoint,
        "stable_run_dir": stable_dir or "UNKNOWN",
        "algorithm_modified": "NO",
        "simulation_validation_performed": "YES" if stable_dir else "NO",
        "interrupted": runtime_status.get("interrupted", summary.get("interrupted", "UNKNOWN")),
    })

    for key in [
        "gazebo_started_once", "rviz_started", "rviz_mode", "rviz_restart_count",
        "rviz_final_alive", "stable_lock", "selected_pose", "slam_started",
        "map_odom_ready", "nav2_ready", "manual_goal_test", "manual_odom_distance_m",
        "explore_lite_started", "frontier_or_goal_count", "path_count",
        "cmd_vel_nonzero_count", "explore_odom_distance_m", "explore_execution_result",
        "explore_completion_reason", "path_without_cmd_vel_events",
        "cmd_vel_without_odom_events", "return_home_attempted", "return_home_result",
        "distance_to_home_start", "distance_to_home_end", "final_visual_hold_started",
        "final_status", "failure_class",
    ]:
        if key in summary:
            metrics[key] = summary[key]

    metrics["rviz_interactive"] = summary.get("rviz_interactive_view", "UNKNOWN")

    for key in [
        "explore_lite_started", "frontier_or_goal_count", "path_count",
        "cmd_vel_nonzero_count", "explore_odom_distance_m", "explore_execution_result",
        "explore_completion_reason", "path_without_cmd_vel_events",
        "cmd_vel_without_odom_events",
    ]:
        if key in watchdog:
            metrics[key] = get_num(watchdog, key)

    if "manual_goal_test" in manual:
        metrics["manual_goal_test"] = as_str(manual.get("manual_goal_test"))
    if "odom_distance_m" in manual:
        metrics["manual_odom_distance_m"] = as_str(manual.get("odom_distance_m"))

    for key in [
        "return_home_attempted", "return_home_result",
        "distance_to_home_start", "distance_to_home_end",
    ]:
        if key in return_home:
            metrics[key] = as_str(return_home.get(key))

    for key in ("nav2_ready", "manual_goal_test", "explore_execution_result"):
        if metrics.get(key) == "SKIP":
            metrics[key] = "FAIL"

    metrics["visual_evidence_collected"] = visual.get("visual_evidence_collected", metrics["visual_evidence_collected"])
    metrics["screenshot_status"] = visual.get("screenshot_status", metrics["screenshot_status"])
    metrics["package_created"] = package.get("package_created", metrics["package_created"])

    validation_result, failure_class = validation(metrics)
    metrics["validation_result"] = validation_result
    if metrics.get("failure_class", "UNKNOWN") in {"UNKNOWN", "NONE", ""}:
        metrics["failure_class"] = failure_class
    elif failure_class != "NONE" and metrics["validation_result"] != "PASS":
        metrics["failure_class"] = failure_class

    write_outputs(root, log_dir, metrics)
    print(json.dumps(metrics, sort_keys=True))


if __name__ == "__main__":
    main()
