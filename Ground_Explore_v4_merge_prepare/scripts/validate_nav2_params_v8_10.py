#!/usr/bin/env python3
import argparse
import json
import sys


REQUIRED_CRITICS = {"BaseObstacle", "PathDist", "GoalDist", "RotateToGoal"}


def get(data, *keys):
    cur = data
    for key in keys:
        if not isinstance(cur, dict) or key not in cur:
            return {}
        cur = cur[key]
    return cur


def yes(ok):
    return "YES" if ok else "NO"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--params", required=True)
    ap.add_argument("--report", required=True)
    ap.add_argument("--json", required=True)
    args = ap.parse_args()
    result = {"nav2_params_validation": "FAIL", "failure_class": "NAV2_PARAMS_INVALID"}
    errors = []
    try:
        import yaml
        with open(args.params, encoding="utf-8") as f:
            data = yaml.safe_load(f) or {}
    except Exception as exc:
        result["yaml_parse"] = "FAIL"
        result["error"] = str(exc)
        data = {}
        errors.append("YAML_PARSE_FAIL")
    c = get(data, "controller_server", "ros__parameters")
    fp = c.get("FollowPath", {}) if isinstance(c, dict) else {}
    planner = get(data, "planner_server", "ros__parameters")
    grid = planner.get("GridBased", {}) if isinstance(planner, dict) else {}
    local = get(data, "local_costmap", "local_costmap", "ros__parameters")
    glob = get(data, "global_costmap", "global_costmap", "ros__parameters")
    bt = get(data, "bt_navigator", "ros__parameters")

    controller_plugins = c.get("controller_plugins", []) if isinstance(c, dict) else []
    critics = fp.get("critics", []) if isinstance(fp, dict) else []
    if not isinstance(controller_plugins, list):
        controller_plugins = [controller_plugins]
    if not isinstance(critics, list):
        critics = [critics]
    robot_frames = []
    for params in [c, bt, local, glob]:
        if isinstance(params, dict) and params.get("robot_base_frame"):
            robot_frames.append(params.get("robot_base_frame"))
    frame_consistent = len(set(robot_frames)) <= 1 and bool(robot_frames)
    scan_topics = []
    for cm in [local, glob]:
        obs = cm.get("obstacle_layer", {}) if isinstance(cm, dict) else {}
        scan = obs.get("scan", {}) if isinstance(obs, dict) else {}
        if isinstance(scan, dict) and scan.get("topic"):
            scan_topics.append(scan.get("topic"))
    scan_ok = all(t in ("/scan", "scan") for t in scan_topics) and bool(scan_topics)

    checks = {
        "controller_server_present": bool(c),
        "controller_plugins_present": "FollowPath" in controller_plugins,
        "followpath_plugin_present": bool(fp.get("plugin")) if isinstance(fp, dict) else False,
        "followpath_critics_present": bool(critics),
        "required_critics_present": REQUIRED_CRITICS.issubset(set(critics)),
        "progress_checker_plugins_present": bool(c.get("progress_checker_plugins")) if isinstance(c, dict) else False,
        "goal_checker_plugins_present": bool(c.get("goal_checker_plugins")) if isinstance(c, dict) else False,
        "planner_plugins_present": bool(planner.get("planner_plugins")) if isinstance(planner, dict) else False,
        "gridbased_plugin_present": bool(grid.get("plugin")) if isinstance(grid, dict) else False,
        "local_costmap_plugins_present": bool(local.get("plugins")) if isinstance(local, dict) else False,
        "global_costmap_plugins_present": bool(glob.get("plugins")) if isinstance(glob, dict) else False,
        "scan_topic_valid": scan_ok,
        "robot_base_frame_consistent": frame_consistent,
        "use_sim_time_true": all(params.get("use_sim_time") is True for params in [c, planner, bt, local, glob] if isinstance(params, dict)),
    }
    for key, ok in checks.items():
        result[key] = "PASS" if ok else "FAIL"
        if not ok:
            errors.append(key)
    result["scan_topics"] = scan_topics
    result["robot_base_frames"] = robot_frames
    if not errors:
        result["nav2_params_validation"] = "PASS"
        result["failure_class"] = "NONE"
    result["errors"] = errors

    with open(args.json, "w", encoding="utf-8") as f:
        json.dump(result, f, indent=2, sort_keys=True)
        f.write("\n")
    with open(args.report, "w", encoding="utf-8") as f:
        f.write("# Nav2 Params Validate V8.10\n\n")
        for k, v in result.items():
            if isinstance(v, (list, dict)):
                f.write(f"{k}={json.dumps(v, sort_keys=True)}\n")
            else:
                f.write(f"{k}={v}\n")
    print(json.dumps(result, sort_keys=True))
    return 0 if result["nav2_params_validation"] == "PASS" else 10


if __name__ == "__main__":
    sys.exit(main())
