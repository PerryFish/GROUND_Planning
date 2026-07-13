#!/usr/bin/env python3
import argparse
import json
from pathlib import Path
import re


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


def node_info_has_name(path, name):
    try:
        text = Path(path).read_text(encoding="utf-8")
    except OSError:
        return False
    return re.search(r"^\s*" + re.escape(name) + r"(?:\s|:|$)", text, re.MULTILINE) is not None


def classify_failure(summary):
    if not summary.get("global_costmap_ready", True):
        return "BLOCKED_BY_GLOBAL_COSTMAP_MAP_NOT_RECEIVED"
    if summary["compute_path_to_pose_server_count"] != 1:
        return "BLOCKED_BY_COMPUTE_ACTION_NOT_READY"
    if summary["navigate_to_pose_server_count"] != 1:
        return "BLOCKED_BY_NAVIGATE_ACTION"
    if summary["raw_goal_count"] == 0:
        return "BLOCKED_BY_EXPLORE_NO_RAW_GOAL"
    if summary["guard_received_goal_count"] == 0:
        return "NAVIGATE_ACTION_CLIENT_CONNECTION_FAILED"
    if summary["planner_call_count"] == 0:
        return "GUARD_COMPUTE_CLIENT_NOT_CALLED"
    if summary["planner_success_count"] == 0:
        return "BLOCKED_BY_NAV2_PLANNER_ALL_CALLS_FAILED"
    return "FUNCTIONAL_ACCEPTANCE_NOT_MET"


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
    planner_contract = env(e / "planner_action_contract.env")
    navigate_contract = env(e / "navigate_action_contract.env")
    costmap_ready = env(e / "costmap_readiness.env")
    compute_count = int(planner_contract.get("observed_server_count", 0))
    global_compute_count = int(planner_contract.get("global_alternative_server_count", 0))
    navigate_count = int(navigate_contract.get("observed_global_server_count", 0))
    summary = {
        "mode": args.mode,
        "clock_received": bool(ready.get("clock_received")),
        "map_received": bool(ready.get("map_received")),
        "planar_tf_ready": bool(ready.get("dynamic_tf_ready")),
        "robot_footprint_ready": bool(ready.get("robot_footprint_ready")),
        "global_costmap_ready": costmap_ready.get("result", "PASS") == "PASS",
        "global_costmap_readiness_result": costmap_ready.get("result", "NOT_RECORDED"),
        "duplicate_critical_node_count": int(duplicate.get("duplicate_critical_node_name_count", duplicate.get("duplicate_critical_node_count", 0))),
        "compute_action_contract": "/p13c/compute_path_to_pose",
        "compute_action_server_count": compute_count,
        "compute_action_server_node": planner_contract.get("observed_server_node", ""),
        "global_compute_action_alternative": "/compute_path_to_pose",
        "global_compute_action_server_count": global_compute_count,
        "navigate_action_contract": "/navigate_to_pose",
        "navigate_action_server_count": navigate_count,
        "navigate_action_server_node": navigate_contract.get("server_node", ""),
        "guard_compute_client_connected": node_info_has_name(e / "guard_node_info.txt", "/p13c/compute_path_to_pose"),
        "explore_navigate_client_connected": node_info_has_name(e / "explore_node_info.txt", "/navigate_to_pose"),
        "compute_path_to_pose_server_count": compute_count,
        "navigate_to_pose_server_count": navigate_count,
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
        "pre_cleanup_stale_pid_count": 0,
        "cleanup_stale_manifest_entry_count": int(proc.get("cleanup_stale_manifest_entry_count", 0)),
        "unexpected_early_exit_count": int(proc.get("unexpected_early_exit_count", 0)),
        "expected_natural_exit_count": int(proc.get("expected_natural_exit_count", 0)),
        "final_stale_pid_count": int(proc.get("cleanup_stale_manifest_entry_count", proc.get("stale_pid_count", 0))),
    }
    required_goal_count = 1 if args.mode == "smoke" else 3
    passed = (
        summary["clock_received"] and summary["map_received"] and summary["planar_tf_ready"] and
        summary["robot_footprint_ready"] and summary["duplicate_critical_node_count"] == 0 and
        summary["compute_path_to_pose_server_count"] == 1 and summary["navigate_to_pose_server_count"] == 1 and
        summary["raw_goal_count"] >= required_goal_count and summary["guard_received_goal_count"] >= required_goal_count and
        summary["planner_call_count"] >= 1 and summary["planner_success_count"] >= 1 and
        summary["forwarded_goal_count"] >= 1 and summary["forwarded_collision_count"] == 0 and
        summary["forwarded_unknown_count"] == 0 and summary["forwarded_out_of_bounds_count"] == 0 and
        summary["nonzero_cmd_vel_count"] == 0 and summary["final_stale_pid_count"] == 0 and
        summary["unexpected_early_exit_count"] == 0
    )
    summary["result"] = "PASS_CLEAN_EXPLORE_SMOKE" if passed and args.mode == "smoke" else ("PASS_DERIVED_BAG_LOCALIZATION_MAPPING_EXPLORE_PLANNING" if passed else "NOT_PASS")
    summary["failure_class"] = "NONE" if passed else classify_failure(summary)
    summary["primary_failure_class"] = summary["failure_class"]
    (e / f"{args.mode}_summary.json").write_text(json.dumps(summary, indent=2, sort_keys=True))
    lines = [f"P13C_{args.mode.upper()}_SUMMARY"] + [f"{k}={v}" for k, v in summary.items()]
    (r / f"{args.mode}_summary.txt").write_text("\n".join(lines) + "\n")
    print("\n".join(lines))
    raise SystemExit(0 if passed else 44)


if __name__ == "__main__":
    main()
