#!/usr/bin/env python3
import argparse
import copy
import os
import sys


TB3_DWB = {
    "controller_frequency": 20.0,
    "min_x_velocity_threshold": 0.001,
    "min_y_velocity_threshold": 0.5,
    "min_theta_velocity_threshold": 0.001,
    "failure_tolerance": 0.3,
    "progress_checker_plugins": ["progress_checker"],
    "goal_checker_plugins": ["goal_checker"],
    "controller_plugins": ["FollowPath"],
    "progress_checker": {
        "plugin": "nav2_controller::SimpleProgressChecker",
        "required_movement_radius": 0.5,
        "movement_time_allowance": 10.0,
    },
    "goal_checker": {
        "plugin": "nav2_controller::SimpleGoalChecker",
        "xy_goal_tolerance": 0.25,
        "yaw_goal_tolerance": 0.25,
        "stateful": True,
    },
    "FollowPath": {
        "plugin": "dwb_core::DWBLocalPlanner",
        "debug_trajectory_details": True,
        "min_vel_x": 0.0,
        "min_vel_y": 0.0,
        "max_vel_x": 0.26,
        "max_vel_y": 0.0,
        "max_vel_theta": 1.0,
        "min_speed_xy": 0.0,
        "max_speed_xy": 0.26,
        "min_speed_theta": 0.0,
        "acc_lim_x": 2.5,
        "acc_lim_y": 0.0,
        "acc_lim_theta": 3.2,
        "decel_lim_x": -2.5,
        "decel_lim_y": 0.0,
        "decel_lim_theta": -3.2,
        "vx_samples": 20,
        "vy_samples": 5,
        "vtheta_samples": 20,
        "sim_time": 1.7,
        "linear_granularity": 0.05,
        "angular_granularity": 0.025,
        "transform_tolerance": 0.2,
        "xy_goal_tolerance": 0.25,
        "trans_stopped_velocity": 0.25,
        "short_circuit_trajectory_evaluation": True,
        "stateful": True,
        "critics": ["RotateToGoal", "Oscillation", "BaseObstacle", "GoalAlign", "PathAlign", "PathDist", "GoalDist"],
        "BaseObstacle.scale": 0.02,
        "PathAlign.scale": 32.0,
        "PathAlign.forward_point_distance": 0.1,
        "GoalAlign.scale": 24.0,
        "GoalAlign.forward_point_distance": 0.1,
        "PathDist.scale": 32.0,
        "GoalDist.scale": 24.0,
        "RotateToGoal.scale": 32.0,
        "RotateToGoal.slowing_factor": 5.0,
        "RotateToGoal.lookahead_time": -1.0,
    },
}

PLANNER = {
    "expected_planner_frequency": 20.0,
    "planner_plugins": ["GridBased"],
    "GridBased": {
        "plugin": "nav2_navfn_planner/NavfnPlanner",
        "tolerance": 0.5,
        "use_astar": False,
        "allow_unknown": True,
    },
}

BT_PLUGIN_LIB_NAMES = [
    "nav2_compute_path_to_pose_action_bt_node",
    "nav2_compute_path_through_poses_action_bt_node",
    "nav2_smooth_path_action_bt_node",
    "nav2_follow_path_action_bt_node",
    "nav2_spin_action_bt_node",
    "nav2_wait_action_bt_node",
    "nav2_assisted_teleop_action_bt_node",
    "nav2_back_up_action_bt_node",
    "nav2_drive_on_heading_bt_node",
    "nav2_clear_costmap_service_bt_node",
    "nav2_is_stuck_condition_bt_node",
    "nav2_goal_reached_condition_bt_node",
    "nav2_goal_updated_condition_bt_node",
    "nav2_globally_updated_goal_condition_bt_node",
    "nav2_is_path_valid_condition_bt_node",
    "nav2_initial_pose_received_condition_bt_node",
    "nav2_reinitialize_global_localization_service_bt_node",
    "nav2_rate_controller_bt_node",
    "nav2_distance_controller_bt_node",
    "nav2_speed_controller_bt_node",
    "nav2_truncate_path_action_bt_node",
    "nav2_truncate_path_local_action_bt_node",
    "nav2_goal_updater_node_bt_node",
    "nav2_recovery_node_bt_node",
    "nav2_pipeline_sequence_bt_node",
    "nav2_round_robin_node_bt_node",
    "nav2_transform_available_condition_bt_node",
    "nav2_time_expired_condition_bt_node",
    "nav2_path_expiring_timer_condition",
    "nav2_distance_traveled_condition_bt_node",
    "nav2_single_trigger_bt_node",
    "nav2_goal_updated_controller_bt_node",
    "nav2_is_battery_low_condition_bt_node",
    "nav2_navigate_through_poses_action_bt_node",
    "nav2_navigate_to_pose_action_bt_node",
    "nav2_remove_passed_goals_action_bt_node",
    "nav2_planner_selector_bt_node",
    "nav2_controller_selector_bt_node",
    "nav2_goal_checker_selector_bt_node",
    "nav2_controller_cancel_bt_node",
    "nav2_path_longer_on_approach_bt_node",
    "nav2_wait_cancel_bt_node",
    "nav2_spin_cancel_bt_node",
    "nav2_back_up_cancel_bt_node",
    "nav2_assisted_teleop_cancel_bt_node",
    "nav2_drive_on_heading_cancel_bt_node",
]


def load_yaml(path):
    try:
        import yaml
    except Exception as exc:
        raise RuntimeError(f"PyYAML is required to generate Nav2 params: {exc}") from exc
    with open(path, encoding="utf-8") as f:
        data = yaml.safe_load(f) or {}
    if not isinstance(data, dict):
        data = {}
    return data, yaml


def ros_params(data, *keys):
    cur = data
    for key in keys:
        cur = cur.setdefault(key, {})
    return cur.setdefault("ros__parameters", {})


def has_complete_controller(data):
    p = data.get("controller_server", {}).get("ros__parameters", {})
    fp = p.get("FollowPath", {})
    return bool(p.get("controller_plugins")) and bool(fp.get("plugin")) and bool(fp.get("critics"))


def find_source(root):
    candidates = [
        os.path.join(root, "config", "nav2_v5_dynamic_params.yaml"),
        os.path.join(root, "config", "nav2_params.yaml"),
        os.path.join(root, "config", "nav2_tb3_params.yaml"),
        os.path.join(root, "config", "nav2_v8_full_params.yaml"),
    ]
    for path in candidates:
        if not os.path.exists(path):
            continue
        try:
            data, _yaml = load_yaml(path)
        except Exception:
            continue
        if has_complete_controller(data):
            return path, data
    official = "/opt/ros/humble/share/nav2_bringup/params/nav2_params.yaml"
    data, _yaml = load_yaml(official)
    return official, data


def merge_missing(target, defaults):
    for key, val in defaults.items():
        if key not in target or target[key] in (None, [], {}):
            target[key] = copy.deepcopy(val)
        elif isinstance(target[key], dict) and isinstance(val, dict):
            merge_missing(target[key], val)


def patch_controller(data):
    p = ros_params(data, "controller_server")
    before_complete = has_complete_controller(data)
    merge_missing(p, TB3_DWB)
    p["use_sim_time"] = True
    if "FollowPath" not in p or not isinstance(p["FollowPath"], dict):
        p["FollowPath"] = copy.deepcopy(TB3_DWB["FollowPath"])
    merge_missing(p["FollowPath"], TB3_DWB["FollowPath"])
    if "FollowPath" not in p.get("controller_plugins", []):
        p["controller_plugins"] = ["FollowPath"]
    return "NO" if before_complete else "YES"


def patch_planner(data):
    p = ros_params(data, "planner_server")
    merge_missing(p, PLANNER)
    p["use_sim_time"] = True


def patch_bt(data, base):
    p = ros_params(data, "bt_navigator")
    had_plugins = bool(p.get("plugin_lib_names"))
    p["use_sim_time"] = True
    p["global_frame"] = "map"
    p["robot_base_frame"] = base
    p["odom_topic"] = "/odom"
    p.setdefault("bt_loop_duration", 10)
    p.setdefault("default_server_timeout", 20)
    p.setdefault("wait_for_service_timeout", 1000)
    if not p.get("plugin_lib_names"):
        p["plugin_lib_names"] = BT_PLUGIN_LIB_NAMES
    return "YES" if had_plugins else "NO"


def patch_costmaps(data, base):
    local = ros_params(data, "local_costmap", "local_costmap")
    local.update({
        "use_sim_time": True,
        "global_frame": "odom",
        "robot_base_frame": base,
        "update_frequency": 5.0,
        "publish_frequency": 2.0,
        "rolling_window": True,
        "width": 3,
        "height": 3,
        "resolution": 0.05,
        "robot_radius": local.get("robot_radius", 0.22),
        "always_send_full_costmap": True,
    })
    if not local.get("plugins"):
        local["plugins"] = ["obstacle_layer", "inflation_layer"]
    local.setdefault("obstacle_layer", {
        "plugin": "nav2_costmap_2d::ObstacleLayer",
        "enabled": True,
        "observation_sources": "scan",
        "scan": {
            "topic": "/scan",
            "max_obstacle_height": 2.0,
            "clearing": True,
            "marking": True,
            "data_type": "LaserScan",
            "raytrace_max_range": 3.0,
            "raytrace_min_range": 0.0,
            "obstacle_max_range": 2.5,
            "obstacle_min_range": 0.0,
        },
    })
    local.setdefault("inflation_layer", {
        "plugin": "nav2_costmap_2d::InflationLayer",
        "cost_scaling_factor": 3.0,
        "inflation_radius": 0.55,
    })
    if isinstance(local.get("obstacle_layer"), dict):
        local["obstacle_layer"].setdefault("scan", {})["topic"] = "/scan"

    glob = ros_params(data, "global_costmap", "global_costmap")
    glob.update({
        "use_sim_time": True,
        "global_frame": "map",
        "robot_base_frame": base,
        "update_frequency": 1.0,
        "publish_frequency": 1.0,
        "resolution": 0.05,
        "track_unknown_space": True,
        "robot_radius": glob.get("robot_radius", 0.22),
        "always_send_full_costmap": True,
    })
    if not glob.get("plugins"):
        glob["plugins"] = ["static_layer", "obstacle_layer", "inflation_layer"]
    glob.setdefault("static_layer", {
        "plugin": "nav2_costmap_2d::StaticLayer",
        "map_subscribe_transient_local": True,
    })
    glob.setdefault("obstacle_layer", copy.deepcopy(local["obstacle_layer"]))
    glob.setdefault("inflation_layer", copy.deepcopy(local["inflation_layer"]))
    if isinstance(glob.get("obstacle_layer"), dict):
        glob["obstacle_layer"].setdefault("scan", {})["topic"] = "/scan"


def patch_common(data, base):
    for node, val in list(data.items()):
        if isinstance(val, dict) and isinstance(val.get("ros__parameters"), dict):
            val["ros__parameters"]["use_sim_time"] = True
            if "robot_base_frame" in val["ros__parameters"]:
                val["ros__parameters"]["robot_base_frame"] = base
            if "odom_topic" in val["ros__parameters"]:
                val["ros__parameters"]["odom_topic"] = "/odom"
            if "scan_topic" in val["ros__parameters"]:
                val["ros__parameters"]["scan_topic"] = "/scan"
            if "map_topic" in val["ros__parameters"]:
                val["ros__parameters"]["map_topic"] = "/map"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--root", required=True)
    ap.add_argument("--run-dir", required=True)
    ap.add_argument("--nav2-base-frame", required=True)
    ap.add_argument("--output", required=True)
    ap.add_argument("--report", required=True)
    args = ap.parse_args()
    source, data = find_source(args.root)
    _data, yaml = load_yaml(source)
    dwb_injected = patch_controller(data)
    patch_planner(data)
    bt_plugins_preserved = patch_bt(data, args.nav2_base_frame)
    patch_costmaps(data, args.nav2_base_frame)
    patch_common(data, args.nav2_base_frame)

    os.makedirs(os.path.dirname(args.output), exist_ok=True)
    with open(args.output, "w", encoding="utf-8") as f:
        yaml.safe_dump(data, f, sort_keys=False)

    controller = data.get("controller_server", {}).get("ros__parameters", {})
    follow = controller.get("FollowPath", {})
    planner = data.get("planner_server", {}).get("ros__parameters", {})
    local = data.get("local_costmap", {}).get("local_costmap", {}).get("ros__parameters", {})
    glob = data.get("global_costmap", {}).get("global_costmap", {}).get("ros__parameters", {})
    values = {
        "source_params_file": source,
        "controller_plugins_present": "YES" if controller.get("controller_plugins") else "NO",
        "followpath_plugin_present": "YES" if follow.get("plugin") else "NO",
        "followpath_critics_present": "YES" if follow.get("critics") else "NO",
        "dwb_critics_injected": dwb_injected,
        "planner_plugins_present": "YES" if planner.get("planner_plugins") else "NO",
        "costmap_plugins_present": "YES" if local.get("plugins") and glob.get("plugins") else "NO",
        "bt_plugins_preserved": bt_plugins_preserved,
    }
    ok = all(values[k] == "YES" for k in [
        "controller_plugins_present",
        "followpath_plugin_present",
        "followpath_critics_present",
        "planner_plugins_present",
        "costmap_plugins_present",
    ])
    values["nav2_params_generation"] = "PASS" if ok else "FAIL"
    with open(args.report, "w", encoding="utf-8") as f:
        f.write("# Nav2 Params Patch V8.10\n\n")
        for k, v in values.items():
            f.write(f"{k}={v}\n")
        f.write(f"output={args.output}\n")
        f.write(f"nav2_base_frame={args.nav2_base_frame}\n")
    for k, v in values.items():
        print(f"{k}={v}")
    return 0 if ok else 10


if __name__ == "__main__":
    try:
        sys.exit(main())
    except Exception as exc:
        print(f"nav2_params_generation=FAIL\nfailure_class=NAV2_PARAMS_GENERATOR_ERROR\nerror={exc}", file=sys.stderr)
        sys.exit(2)
