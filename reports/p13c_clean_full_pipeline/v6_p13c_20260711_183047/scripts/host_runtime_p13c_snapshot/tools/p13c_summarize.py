#!/usr/bin/env python3
import argparse
import json
from pathlib import Path


def load_json(path):
    try:
        return json.load(open(path))
    except Exception:
        return {}


def env(path):
    d = {}
    if Path(path).exists():
        for line in Path(path).read_text().splitlines():
            if "=" in line:
                k, v = line.split("=", 1)
                d[k] = v
    return d


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--report-dir", required=True)
    p.add_argument("--mode", default="smoke")
    args = p.parse_args()
    r = Path(args.report_dir)
    e = r / "evidence"
    ready = load_json(e / "readiness.json")
    guard = load_json(e / "explore_guard_results.json")
    cmd = load_json(e / "cmd_vel_monitor.json")
    proc = env(e / "process_stop_metrics.env")
    duplicate = env(e / "duplicate_graph.env")
    summary = {
        "mode": args.mode,
        "clock_received": bool(ready.get("clock_received")),
        "map_received": bool(ready.get("map_received")),
        "planar_tf_ready": bool(ready.get("dynamic_tf_ready")),
        "robot_footprint_ready": bool(ready.get("robot_footprint_ready")),
        "duplicate_critical_node_count": int(duplicate.get("duplicate_critical_node_count", 0)),
        "compute_path_to_pose_server_count": int((e / "compute_path_to_pose_server_count.txt").read_text().strip() or 0) if (e / "compute_path_to_pose_server_count.txt").exists() else 0,
        "navigate_to_pose_server_count": int((e / "navigate_to_pose_server_count.txt").read_text().strip() or 0) if (e / "navigate_to_pose_server_count.txt").exists() else 0,
        "raw_goal_count": int(guard.get("raw_goal_count", 0)),
        "guard_received_goal_count": int(guard.get("guard_received_goal_count", 0)),
        "planner_call_count": int(guard.get("planner_call_count", 0)),
        "planner_success_count": int(guard.get("planner_success_count", 0)),
        "forwarded_goal_count": int(guard.get("forwarded_goal_count", 0)),
        "forwarded_collision_count": int(guard.get("forwarded_collision_path_count", 0)),
        "forwarded_unknown_count": int(guard.get("forwarded_unknown_count", 0)),
        "forwarded_out_of_bounds_count": int(guard.get("forwarded_out_of_bounds_count", 0)),
        "nonzero_cmd_vel_count": int(cmd.get("nonzero_cmd_vel_total_count", 0)),
        "stale_pid_count": int(proc.get("stale_pid_count", 0)),
    }
    passed = (
        summary["clock_received"] and summary["map_received"] and summary["planar_tf_ready"] and
        summary["robot_footprint_ready"] and summary["duplicate_critical_node_count"] == 0 and
        summary["compute_path_to_pose_server_count"] == 1 and summary["navigate_to_pose_server_count"] == 1 and
        summary["raw_goal_count"] >= 3 and summary["guard_received_goal_count"] >= 3 and
        summary["planner_call_count"] >= 1 and summary["planner_success_count"] >= 1 and
        summary["forwarded_goal_count"] >= 1 and summary["forwarded_collision_count"] == 0 and
        summary["forwarded_unknown_count"] == 0 and summary["forwarded_out_of_bounds_count"] == 0 and
        summary["nonzero_cmd_vel_count"] == 0 and summary["stale_pid_count"] == 0
    )
    summary["result"] = "PASS_CLEAN_EXPLORE_SMOKE" if passed and args.mode == "smoke" else ("PASS_DERIVED_BAG_LOCALIZATION_MAPPING_EXPLORE_PLANNING" if passed else "NOT_PASS")
    (e / f"{args.mode}_summary.json").write_text(json.dumps(summary, indent=2, sort_keys=True))
    lines = [f"P13C_{args.mode.upper()}_SUMMARY"] + [f"{k}={v}" for k, v in summary.items()]
    (r / f"{args.mode}_summary.txt").write_text("\n".join(lines) + "\n")
    print("\n".join(lines))


if __name__ == "__main__":
    main()
