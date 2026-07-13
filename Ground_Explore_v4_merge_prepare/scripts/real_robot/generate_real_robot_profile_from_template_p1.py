#!/usr/bin/env python3
import json
import os
import sys


ROOT = "/home/nuaa/ZHY/Ground_Explore_v4"
CONFIG_DIR = os.path.join(ROOT, "config/real_robot")
REPORT_DIR = os.path.join(ROOT, "reports/real_robot")
OUT_PROFILE = os.path.join(CONFIG_DIR, "generated_real_robot_profile_DRY_RUN.yaml")
OUT_REPORT = os.path.join(REPORT_DIR, "P1_GENERATED_REAL_ROBOT_DRY_RUN_PROFILE.md")


def read_text(path):
    with open(path, encoding="utf-8") as f:
        return f.read()


def load_yaml_or_empty(path):
    text = read_text(path)
    try:
        import yaml
        data = yaml.safe_load(text) or {}
        return data if isinstance(data, dict) else {}
    except Exception:
        return {}


def emit_yaml(data):
    try:
        import yaml
        return yaml.safe_dump(data, sort_keys=False)
    except Exception:
        return json.dumps(data, indent=2, sort_keys=False)


def main():
    os.makedirs(CONFIG_DIR, exist_ok=True)
    os.makedirs(REPORT_DIR, exist_ok=True)

    topic_path = os.path.join(CONFIG_DIR, "real_robot_topic_mapping_template.yaml")
    frames_path = os.path.join(CONFIG_DIR, "real_robot_frames_template.yaml")
    safety_path = os.path.join(CONFIG_DIR, "real_robot_safety_limits_template.yaml")
    required = [topic_path, frames_path, safety_path]
    missing = [path for path in required if not os.path.exists(path)]
    if missing:
        print("missing_templates=" + ",".join(missing), file=sys.stderr)
        return 2

    topic_mapping = load_yaml_or_empty(topic_path)
    frames = load_yaml_or_empty(frames_path)
    safety = load_yaml_or_empty(safety_path)

    profile = {
        "profile_name": "real_robot_DRY_RUN",
        "generated_by": "scripts/real_robot/generate_real_robot_profile_from_template_p1.py",
        "use_sim_time": False,
        "publish_cmd_vel": False,
        "start_nav2": False,
        "start_slam": False,
        "start_rviz": False,
        "active_control_enabled": False,
        "read_only_graph_check": True,
        "source_templates": {
            "topic_mapping": topic_path,
            "frames": frames_path,
            "safety_limits": safety_path,
        },
        "robot": topic_mapping.get("robot", {
            "name": "CHANGE_ME",
            "model": "CHANGE_ME",
            "base_frame": "base_link",
            "base_footprint_frame": "base_footprint",
            "odom_frame": "odom",
            "map_frame": "map",
        }),
        "topics": topic_mapping.get("topics", {
            "scan": "/scan",
            "odom": "/odom",
            "imu": "/imu",
            "cmd_vel_input": "/cmd_vel_nav",
            "cmd_vel_output": "/cmd_vel",
            "tf": "/tf",
            "tf_static": "/tf_static",
            "map": "/map",
        }),
        "drivers": topic_mapping.get("drivers", {}),
        "frames": frames.get("frames", {}),
        "required_tf": frames.get("required_tf", []),
        "safety": safety.get("safety", {}),
        "velocity_limits_initial_test": safety.get("velocity_limits_initial_test", {
            "max_linear_x": 0.05,
            "max_angular_z": 0.2,
        }),
        "stop_conditions": safety.get("stop_conditions", {}),
        "notes": [
            "Dry-run profile only.",
            "Do not connect this profile to physical base motion.",
            "Do not publish /cmd_vel in P1.",
        ],
    }
    profile["safety"]["active_control_enabled"] = False

    with open(OUT_PROFILE, "w", encoding="utf-8") as f:
        f.write("# Generated P1 real robot dry-run profile. Do not use for active control.\n")
        f.write(emit_yaml(profile))

    with open(OUT_REPORT, "w", encoding="utf-8") as f:
        f.write("# P1 Generated Real Robot Dry Run Profile\n\n")
        f.write("GROUND_EXPLORE_V4_P1_GENERATED_REAL_ROBOT_DRY_RUN_PROFILE\n")
        f.write(f"root={ROOT}\n")
        f.write("publish_cmd_vel=false\n")
        f.write("start_nav2=false\n")
        f.write("start_slam=false\n")
        f.write("start_rviz=false\n")
        f.write("use_sim_time=false\n")
        f.write("active_control_enabled=false\n")
        f.write(f"generated_profile={OUT_PROFILE}\n")
        f.write("real_cmd_vel_published=NO\n")

    print(f"generated_profile={OUT_PROFILE}")
    print(f"report={OUT_REPORT}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
