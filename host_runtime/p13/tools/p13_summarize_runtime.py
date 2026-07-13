#!/usr/bin/env python3
import argparse
import json
from pathlib import Path


def load_json(path):
    try:
        return json.load(open(path))
    except Exception:
        return {}


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--report-dir", required=True)
    p.add_argument("--summary-txt", required=True)
    p.add_argument("--summary-json", required=True)
    args = p.parse_args()
    r = Path(args.report_dir)
    e = r / "evidence"
    dds = {}
    env = e / "dds_socket_probe.env"
    state_env = Path("/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping/host_runtime/p13/state/preflight.env")
    source_env = env if env.exists() else state_env
    if source_env.exists():
        for line in source_env.read_text().splitlines():
            if "=" in line:
                k, v = line.split("=", 1); dds[k] = v
    ready = load_json(e / "readiness.json")
    planner = load_json(e / "planner_results.json")
    explore = load_json(e / "explore_guard_results.json")
    cmd = load_json(e / "cmd_vel_monitor.json")
    summary = {
        "execution_environment": dds.get("execution_environment", "UNKNOWN"),
        "dds_socket_probe_result": dds.get("dds_socket_probe_result", "UNKNOWN"),
        "host_execution_required": dds.get("host_execution_required", "UNKNOWN"),
        "selected_rmw": dds.get("selected_rmw", ""),
        "clock_received": ready.get("clock_received", False),
        "map_received": ready.get("map_received", False),
        "dynamic_tf_ready": ready.get("dynamic_tf_ready", False),
        "robot_footprint_ready": ready.get("robot_footprint_ready", False),
        "planner_success_count": planner.get("success_count", 0),
        "planner_valid_goal_count": planner.get("valid_goal_count", 0),
        "planner_success_rate": planner.get("success_rate", 0.0),
        "explore_forwarded_goal_count": explore.get("forwarded_goal_count", 0),
        "nonzero_cmd_vel_total_count": cmd.get("nonzero_cmd_vel_total_count", 0),
    }
    Path(args.summary_json).write_text(json.dumps(summary, indent=2, sort_keys=True))
    lines = ["P13_HOST_RUNTIME_SUMMARY"] + [f"{k}={v}" for k, v in summary.items()]
    Path(args.summary_txt).write_text("\n".join(lines) + "\n")
    print("\n".join(lines))


if __name__ == "__main__":
    main()
