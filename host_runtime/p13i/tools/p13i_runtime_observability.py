#!/usr/bin/env python3
import argparse
import json
from pathlib import Path
import re


def read(path):
    try:
        return Path(path).read_text(encoding="utf-8", errors="replace")
    except OSError:
        return ""


def first_int(pattern, text, default=0):
    match = re.search(pattern, text, re.MULTILINE | re.IGNORECASE)
    return int(match.group(1)) if match else default


def action_count(text):
    return first_int(r"^Action servers:\s*(\d+)\s*$", text)


def clock_stamp(text):
    sec = re.search(r"\bsec:\s*(\d+)", text)
    nanosec = re.search(r"\bnanosec:\s*(\d+)", text)
    if not sec:
        return None
    return int(sec.group(1)) + (int(nanosec.group(1)) if nanosec else 0) * 1e-9


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--report-dir", required=True)
    args = parser.parse_args()
    report = Path(args.report_dir)
    evidence = report / "evidence"
    explore_log = read(report / "logs/explore_lite.log")
    explore_node = read(evidence / "explore_node_info.txt")
    runtime_params = read(evidence / "explore_runtime_params.txt")
    map_info = read(evidence / "map_topic_info_verbose.txt")
    map_updates_info = read(evidence / "map_updates_topic_info_verbose.txt")
    navigate_info = read(evidence / "navigate_action_info_after_explore.txt")
    compute_info = read(evidence / "compute_action_info_after_explore.txt")
    tf_samples = read(evidence / "map_to_base_footprint_samples.txt")
    clock_1 = clock_stamp(read(evidence / "clock_after_explore_1.txt"))
    clock_2 = clock_stamp(read(evidence / "clock_after_explore_2.txt"))
    frontier_counts = [int(value) for value in re.findall(r"found\s+(\d+)\s+frontiers", explore_log, re.IGNORECASE)]
    result = {
        "explore_runtime_params_verified": all(f"parameter={name} rc=0" in runtime_params for name in ("use_sim_time", "navigate_action_name", "costmap_topic", "costmap_updates_topic", "robot_base_frame", "planner_frequency", "min_frontier_size")),
        "explore_subscribed_to_map": bool(re.search(r"Subscriptions:.*?/map(?:\s|$)", explore_node, re.DOTALL)) or "/map" in explore_node,
        "map_publisher_count": first_int(r"Publisher count:\s*(\d+)", map_info),
        "map_subscriber_count": first_int(r"Subscription count:\s*(\d+)", map_info),
        "map_update_publisher_count": first_int(r"Publisher count:\s*(\d+)", map_updates_info),
        "map_update_required": False,
        "navigate_action_contract": "/navigate_to_pose",
        "navigate_action_server_count": action_count(navigate_info),
        "compute_action_contract": "/p13c/compute_path_to_pose",
        "compute_action_server_count": action_count(compute_info),
        "sim_time_advancing_after_explore_start": clock_1 is not None and clock_2 is not None and clock_2 > clock_1,
        "clock_first_stamp": clock_1,
        "clock_latest_stamp": clock_2,
        "tf_sample_count": len(re.findall(r"At time|Translation:|transform", tf_samples, re.IGNORECASE)),
        "tf_failure_count": len(re.findall(r"Exception|Failure|Could not transform|extrapolation", tf_samples, re.IGNORECASE)),
        "explore_map_callback_count": len(re.findall(r"received full new map", explore_log, re.IGNORECASE)),
        "frontier_search_cycle_count": len(frontier_counts),
        "frontier_candidate_count": max(frontier_counts) if frontier_counts else 0,
        "navigate_goal_send_attempt_count": len(re.findall(r"Sending goal to move base", explore_log, re.IGNORECASE)),
        "explore_timer_cycle_count": len(frontier_counts),
    }
    (evidence / "runtime_observability.json").write_text(json.dumps(result, indent=2, sort_keys=True), encoding="utf-8")
    print(json.dumps(result, indent=2, sort_keys=True))


if __name__ == "__main__":
    main()
