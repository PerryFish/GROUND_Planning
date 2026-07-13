#!/usr/bin/env python3
import argparse
import csv
import glob
import json
import os
from datetime import datetime


ROOT_DEFAULT = "/home/nuaa/ZHY/Ground_Explore_v4"
FIELDS = [
    "root", "log_dir", "stable_run_dir", "stable_entrypoint",
    "algorithm_modified", "simulation_validation_performed",
    "gazebo_started_once", "rviz_started", "rviz_mode", "rviz_restart_count",
    "stable_lock", "selected_pose", "slam_started", "map_odom_ready",
    "nav2_ready", "manual_goal_test", "manual_odom_distance_m",
    "explore_lite_started", "frontier_or_goal_count", "path_count",
    "cmd_vel_nonzero_count", "explore_odom_distance_m",
    "explore_execution_result", "explore_completion_reason",
    "path_without_cmd_vel_events", "cmd_vel_without_odom_events",
    "return_home_attempted", "return_home_result", "distance_to_home_start",
    "distance_to_home_end", "final_status", "failure_class",
    "visual_evidence_collected", "screenshot_status", "package_created",
    "validation_result",
]


def read_text(path):
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            return f.read()
    except OSError:
        return ""


def read_kv(path):
    data = {}
    for raw in read_text(path).splitlines():
        line = raw.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        k, v = line.split("=", 1)
        data[k.strip()] = v.strip()
    return data


def read_json(path):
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


def locate_stable_run_dir(log_dir):
    p = os.path.join(log_dir, "stable_run_dir.txt")
    if os.path.exists(p):
        value = read_text(p).strip()
        if value and value != "UNKNOWN" and os.path.isdir(value):
            return value
    console = os.path.join(log_dir, "logs", "stable_entrypoint_console.log")
    for line in read_text(console).splitlines():
        if line.startswith("run_dir="):
            value = line.split("=", 1)[1].strip()
            if os.path.isdir(value):
                return value
        if line.startswith("FINAL_SUMMARY="):
            value = os.path.dirname(line.split("=", 1)[1].strip())
            if os.path.isdir(value):
                return value
    return ""


def locate_summary(stable_dir):
    if not stable_dir:
        return ""
    paths = sorted(glob.glob(os.path.join(stable_dir, "*FINAL_SUMMARY.md")))
    return paths[-1] if paths else ""


def validate(metrics):
    failures = []
    partials = []

    def need(key, good):
        if metrics.get(key) not in good:
            failures.append(f"{key}={metrics.get(key, 'UNKNOWN')}")

    if metrics.get("simulation_validation_performed") != "YES":
        failures.append("simulation_validation_performed=NO")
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
    dist = to_float(metrics.get("explore_odom_distance_m"))
    path_no_cmd = to_int(metrics.get("path_without_cmd_vel_events"))
    cmd_no_odom = to_int(metrics.get("cmd_vel_without_odom_events"))
    if path_count is None or path_count <= 0:
        failures.append(f"path_count={metrics.get('path_count', 'UNKNOWN')}")
    if cmd_count is None or cmd_count <= 0:
        failures.append(f"cmd_vel_nonzero_count={metrics.get('cmd_vel_nonzero_count', 'UNKNOWN')}")
    if dist is None or dist < 2.0:
        failures.append(f"explore_odom_distance_m={metrics.get('explore_odom_distance_m', 'UNKNOWN')}")
    if path_no_cmd is not None and path_no_cmd > 3:
        partials.append(f"path_without_cmd_vel_events={path_no_cmd}")
    if cmd_no_odom is not None and cmd_no_odom > 3:
        partials.append(f"cmd_vel_without_odom_events={cmd_no_odom}")
    need("return_home_attempted", {"YES"})
    if metrics.get("return_home_result") not in {"PASS", "PARTIAL"}:
        partials.append(f"return_home_result={metrics.get('return_home_result', 'UNKNOWN')}")

    if failures:
        return "FAIL", ";".join(failures)
    if partials:
        return "PARTIAL", ";".join(partials)
    return "PASS", "NONE"


def write_outputs(root, log_dir, metrics):
    reports = os.path.join(root, "reports")
    os.makedirs(reports, exist_ok=True)
    generated = datetime.now().astimezone().isoformat(timespec="seconds")

    with open(os.path.join(log_dir, "V8_17_SIM_VALIDATION_METRICS.json"), "w", encoding="utf-8") as f:
        json.dump(metrics, f, indent=2, sort_keys=True)
        f.write("\n")
    with open(os.path.join(log_dir, "V8_17_SIM_VALIDATION_METRICS.csv"), "w", newline="", encoding="utf-8") as f:
        writer = csv.writer(f)
        writer.writerow(["key", "value"])
        for key in FIELDS:
            writer.writerow([key, metrics.get(key, "UNKNOWN")])

    with open(os.path.join(reports, "V8_17_SIM_VALIDATION_METRICS.md"), "w", encoding="utf-8") as f:
        f.write("# V8.17 Simulation Validation Metrics\n\n")
        f.write(f"generated_at={generated}\n\n")
        f.write("GROUND_EXPLORE_V4_V8_17_SIM_VALIDATION_METRICS\n")
        for key in [
            "root", "log_dir", "stable_run_dir", "stable_entrypoint",
            "algorithm_modified", "simulation_validation_performed",
            "gazebo_started_once", "rviz_started", "stable_lock", "slam_started",
            "map_odom_ready", "nav2_ready", "manual_goal_test",
            "manual_odom_distance_m", "explore_lite_started",
            "frontier_or_goal_count", "path_count", "cmd_vel_nonzero_count",
            "explore_odom_distance_m", "explore_execution_result",
            "return_home_attempted", "return_home_result", "validation_result",
            "failure_class",
        ]:
            f.write(f"{key}={metrics.get(key, 'UNKNOWN')}\n")

    with open(os.path.join(reports, "V8_17_SIM_VALIDATION_SUMMARY.md"), "w", encoding="utf-8") as f:
        f.write("# V8.17 Simulation Validation Summary\n\n")
        f.write(f"generated_at={generated}\n\n")
        f.write("GROUND_EXPLORE_V4_V8_17_FORCED_HOST_SIM_VALIDATION_SUMMARY\n")
        f.write(f"root={root}\n")
        f.write("algorithm_modified=NO\n")
        f.write("real_robot_connected=NO\n")
        f.write("real_cmd_vel_published=NO\n")
        f.write(f"force_host_validation={metrics.get('force_host_validation', 'UNKNOWN')}\n")
        f.write(f"simulation_validation_performed={metrics.get('simulation_validation_performed', 'NO')}\n")
        f.write(f"stable_entrypoint={metrics.get('stable_entrypoint', 'UNKNOWN')}\n")
        f.write(f"stable_run_dir={metrics.get('stable_run_dir', 'UNKNOWN')}\n")
        f.write(f"log_dir={log_dir}\n")
        f.write("environment_warning_only=YES\n")
        f.write("environment_blocks_run=NO\n")
        for key in [
            "gazebo_started_once", "rviz_started", "stable_lock", "slam_started",
            "map_odom_ready", "nav2_ready", "manual_goal_test",
            "explore_lite_started", "frontier_or_goal_count", "path_count",
            "cmd_vel_nonzero_count", "explore_odom_distance_m",
            "explore_execution_result", "return_home_attempted",
            "return_home_result", "visual_evidence_collected",
            "screenshot_status", "package_created",
        ]:
            f.write(f"{key}={metrics.get(key, 'UNKNOWN')}\n")
        f.write(f"debug_package={root}/latest_v8_17_forced_host_sim_validation_package.tar.gz\n")
        f.write(f"validation_result={metrics.get('validation_result', 'FAIL')}\n")
        f.write(f"main_findings={metrics.get('failure_class', 'UNKNOWN')}\n")
        f.write("recommended_next_stage=FREEZE_SIM_BASELINE_OR_OPTIONAL_PARAMETER_TUNING\n")
        f.write(f"final_status={metrics.get('validation_result', 'FAIL')}\n")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--root", default=ROOT_DEFAULT)
    ap.add_argument("--log-dir", required=True)
    args = ap.parse_args()
    root = os.path.realpath(args.root)
    log_dir = os.path.realpath(args.log_dir)
    os.makedirs(log_dir, exist_ok=True)

    runtime = read_kv(os.path.join(log_dir, "v8_17_runtime_status.env"))
    visual = read_kv(os.path.join(log_dir, "V8_17_SIM_VALIDATION_VISUAL_EVIDENCE.md"))
    package = read_kv(os.path.join(log_dir, "V8_17_SIM_VALIDATION_PACKAGE_SUMMARY.md"))
    stable_dir = locate_stable_run_dir(log_dir)
    summary = read_kv(locate_summary(stable_dir))
    stable_entrypoint = read_text(os.path.join(log_dir, "selected_stable_entrypoint.txt")).strip() or "UNKNOWN"

    watchdog = read_json(first_existing([
        os.path.join(stable_dir, "explore_execution_watchdog_v8_14_1.json"),
        os.path.join(stable_dir, "explore_execution_watchdog_v8_14.json"),
    ]))
    manual = read_json(first_existing([
        os.path.join(stable_dir, "manual_goal_v8_14_1_result.json"),
        os.path.join(stable_dir, "manual_goal_v8_14_result.json"),
    ]))
    return_home = read_json(first_existing([
        os.path.join(stable_dir, "return_home_v8_14_1.json"),
        os.path.join(stable_dir, "return_home_v8_14.json"),
    ]))

    metrics = {key: "UNKNOWN" for key in FIELDS}
    metrics.update({
        "root": root,
        "log_dir": log_dir,
        "stable_run_dir": stable_dir or "UNKNOWN",
        "stable_entrypoint": stable_entrypoint,
        "algorithm_modified": "NO",
        "force_host_validation": runtime.get("force_host_validation", os.environ.get("FORCE_HOST_VALIDATION", "UNKNOWN")),
        "simulation_validation_performed": "YES" if stable_dir and runtime.get("skipped_stable_run") != "YES" else "NO",
        "visual_evidence_collected": visual.get("visual_evidence_collected", "UNKNOWN"),
        "screenshot_status": visual.get("screenshot_status", "UNKNOWN"),
        "package_created": package.get("package_created", "UNKNOWN"),
    })

    for key in [
        "gazebo_started_once", "rviz_started", "rviz_mode", "rviz_restart_count",
        "stable_lock", "selected_pose", "slam_started", "map_odom_ready",
        "nav2_ready", "manual_goal_test", "manual_odom_distance_m",
        "explore_lite_started", "frontier_or_goal_count", "path_count",
        "cmd_vel_nonzero_count", "explore_odom_distance_m",
        "explore_execution_result", "explore_completion_reason",
        "path_without_cmd_vel_events", "cmd_vel_without_odom_events",
        "return_home_attempted", "return_home_result", "distance_to_home_start",
        "distance_to_home_end", "final_status", "failure_class",
    ]:
        if key in summary:
            metrics[key] = summary[key]

    for key in [
        "explore_lite_started", "frontier_or_goal_count", "path_count",
        "cmd_vel_nonzero_count", "explore_odom_distance_m",
        "explore_execution_result", "explore_completion_reason",
        "path_without_cmd_vel_events", "cmd_vel_without_odom_events",
    ]:
        if key in watchdog:
            metrics[key] = as_str(watchdog.get(key))
    if "manual_goal_test" in manual:
        metrics["manual_goal_test"] = as_str(manual.get("manual_goal_test"))
    if "odom_distance_m" in manual:
        metrics["manual_odom_distance_m"] = as_str(manual.get("odom_distance_m"))
    for key in ["return_home_attempted", "return_home_result", "distance_to_home_start", "distance_to_home_end"]:
        if key in return_home:
            metrics[key] = as_str(return_home.get(key))

    for key in ("nav2_ready", "manual_goal_test", "explore_execution_result"):
        if metrics.get(key) == "SKIP":
            metrics[key] = "FAIL"

    validation_result, failure_class = validate(metrics)
    metrics["validation_result"] = validation_result
    if metrics.get("failure_class", "UNKNOWN") in {"UNKNOWN", "NONE", ""} or validation_result != "PASS":
        metrics["failure_class"] = failure_class

    write_outputs(root, log_dir, metrics)
    print(json.dumps(metrics, sort_keys=True))


if __name__ == "__main__":
    main()

