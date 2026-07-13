#!/usr/bin/env python3
import json
from pathlib import Path
import sys


def env(path):
    result = {}
    if path.exists():
        for line in path.read_text(errors="replace").splitlines():
            if "=" in line:
                key, value = line.split("=", 1)
                result[key] = value
    return result


def integer(data, key):
    try:
        return int(float(data.get(key, 0)))
    except (TypeError, ValueError):
        return 0


def main():
    report = Path(sys.argv[1])
    evidence = report / "evidence"
    metrics = env(evidence / "p13x_runtime_metrics.env")
    guard = {}
    guard_path = evidence / "explore_guard_results.json"
    if guard_path.exists():
        guard = json.loads(guard_path.read_text())
    cmd = json.loads((evidence / "cmd_vel_monitor.json").read_text()) if (evidence / "cmd_vel_monitor.json").exists() else {}
    proc = env(evidence / "process_stop_metrics.env")
    ready = json.loads((evidence / "readiness.json").read_text()) if (evidence / "readiness.json").exists() else {}
    costmap = env(evidence / "costmap_readiness.env")
    bag_exit = (report / "logs/bag_play.exit_code").read_text().strip() if (report / "logs/bag_play.exit_code").exists() else ""
    raw = integer(guard, "raw_goal_count")
    received = integer(guard, "guard_received_goal_count")
    calls = integer(guard, "planner_call_count")
    successes = integer(guard, "planner_success_count")
    forwarded = integer(guard, "forwarded_goal_count")
    cloud = integer(metrics, "cloud_registered_count")
    odom = integer(metrics, "ground_odom_count")
    tf_attempts = integer(metrics, "tf_lookup_attempt_count")
    tf_success = integer(metrics, "tf_lookup_success_count")
    planner_ratio = successes / calls if calls else 0.0
    forwarded_ratio = forwarded / successes if successes else 0.0
    cloud_odom_ratio = odom / cloud if cloud else 0.0
    tf_ratio = tf_success / tf_attempts if tf_attempts else 0.0
    metrics_out = {
        "mode": "full_derived_shadow",
        "clock_received": bool(ready.get("clock_received")),
        "map_received": bool(ready.get("map_received")),
        "global_costmap_ready": costmap.get("result") == "PASS",
        "compute_action_contract": "/p13c/compute_path_to_pose",
        "compute_action_server_count": integer(env(evidence / "planner_action_contract.env"), "observed_server_count"),
        "global_compute_action_server_count": integer(env(evidence / "planner_action_contract.env"), "global_alternative_server_count"),
        "navigate_action_server_count": integer(env(evidence / "navigate_action_contract.env"), "observed_global_server_count") or integer(env(evidence / "navigate_action_contract.env"), "global_server_count"),
        "explore_navigate_client_connected": bool(integer(env(evidence / "explore_navigate_runtime_contract.env"), "global_client_count") >= 1),
        "guard_compute_client_connected": "/p13c/compute_path_to_pose" in (evidence / "guard_node_info.txt").read_text(errors="replace") if (evidence / "guard_node_info.txt").exists() else False,
        "cloud_registered_count": cloud, "ground_odom_count": odom,
        "ground_odom_to_cloud_ratio": cloud_odom_ratio,
        "map_message_count": integer(metrics, "map_count"), "tf_message_count": integer(metrics, "tf_count"),
        "map_to_base_tf_lookup_success_ratio": tf_ratio,
        "frontier_message_count": integer(metrics, "frontier_count"),
        "raw_goal_count": raw, "raw_distinct_goal_count": integer(guard, "raw_distinct_goal_count"),
        "guard_received_goal_count": received, "planner_call_count": calls,
        "planner_success_count": successes, "planner_success_ratio": planner_ratio,
        "forwarded_goal_count": forwarded, "forwarded_to_success_ratio": forwarded_ratio,
        "forwarded_collision_count": integer(guard, "forwarded_collision_path_count"),
        "forwarded_unknown_count": integer(guard, "forwarded_unknown_count"),
        "forwarded_out_of_bounds_count": integer(guard, "forwarded_out_of_bounds_count"),
        "nonzero_cmd_vel_count": int(cmd.get("nonzero_cmd_vel_total_count", -1)),
        "unexpected_early_exit_count": integer(proc, "unexpected_early_exit_count"),
        "duplicate_critical_node_count": integer(env(evidence / "duplicate_graph.env"), "duplicate_critical_node_name_count"),
        "pid_command_mismatch_count": integer(proc, "pid_command_mismatch_count"),
        "bag_playback_completed": bag_exit == "0",
        "bag_playback_natural_exit": bag_exit == "0",
        "remaining_owned_process_count": integer(proc, "remaining_owned_process_count"),
        "remaining_helper_process_count": integer(proc, "remaining_owned_process_count"),
        "remaining_p13c_node_count": integer(env(evidence / "stale_planner_precheck.env"), "remaining_p13c_node_count"),
        "forced_sigkill_count": integer(proc, "forced_sigkill_count"),
    }
    failure = "NONE"
    checks = [
        (metrics_out["bag_playback_completed"], "BAG_PLAYBACK_EARLY_EXIT"),
        (metrics_out["clock_received"], "LOCALIZATION_INPUT_INSUFFICIENT"),
        (metrics_out["global_costmap_ready"], "GLOBAL_COSTMAP_NOT_READY"),
        (cloud >= 4000, "LOCALIZATION_INPUT_INSUFFICIENT"),
        (odom >= 4000 and cloud_odom_ratio >= 0.99, "GROUND_ODOM_INSUFFICIENT"),
        (tf_ratio >= 0.99, "TF_LOOKUP_RATIO_TOO_LOW"),
        (metrics_out["frontier_message_count"] >= 5, "EXPLORE_NO_FRONTIER"),
        (raw >= 3, "EXPLORE_NO_RAW_GOAL"),
        (received >= 3, "GUARD_GOAL_NOT_RECEIVED"),
        (calls >= 3, "PLANNER_NOT_CALLED"),
        (successes >= 3 and planner_ratio >= 0.80, "PLANNER_SUCCESS_RATIO_TOO_LOW"),
        (forwarded >= 3 and forwarded_ratio >= 0.80, "NO_FORWARDED_SAFE_GOAL"),
        (metrics_out["forwarded_collision_count"] == 0 and metrics_out["forwarded_unknown_count"] == 0 and metrics_out["forwarded_out_of_bounds_count"] == 0, "INVALID_FORWARDED_GOAL"),
        (metrics_out["nonzero_cmd_vel_count"] == 0, "NONZERO_CMD_VEL_DETECTED"),
        (metrics_out["unexpected_early_exit_count"] == 0, "UNEXPECTED_PROCESS_EXIT"),
        (metrics_out["remaining_owned_process_count"] == 0 and metrics_out["remaining_p13c_node_count"] == 0, "CLEANUP_INCOMPLETE"),
    ]
    for passed, name in checks:
        if not passed:
            failure = name
            break
    metrics_out["result"] = "PASS_FULL_DERIVED_SHADOW" if failure == "NONE" else "NOT_PASS"
    metrics_out["failure_class"] = failure
    metrics_out["primary_failure_class"] = failure
    (evidence / "full_derived_summary.json").write_text(json.dumps(metrics_out, indent=2, sort_keys=True))
    (report / "full_derived_summary.txt").write_text("\n".join(["P13X_FULL_DERIVED_SUMMARY"] + [f"{k}={v}" for k, v in metrics_out.items()]) + "\n")
    print(json.dumps(metrics_out, indent=2, sort_keys=True))
    raise SystemExit(0 if failure == "NONE" else 82)


if __name__ == "__main__":
    main()
