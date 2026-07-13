#!/usr/bin/env python3
import json
import os
import re
from pathlib import Path


def root_dir() -> Path:
    return Path(__file__).resolve().parents[2]


def parse_kv(path: Path) -> dict:
    data = {}
    if not path.exists():
        return data
    for line in path.read_text(encoding="utf-8", errors="replace").splitlines():
        if "=" in line and not line.startswith("#"):
            key, value = line.split("=", 1)
            key = key.strip()
            if re.match(r"^[A-Za-z0-9_]+$", key):
                data[key] = value.strip()
    return data


def yaml_quote(value) -> str:
    text = str(value)
    return '"' + text.replace('"', '\\"') + '"'


def write(path: Path, text: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")


def main() -> int:
    root = root_dir()
    reports = root / "reports" / "jetson_nano_deployment"
    config = root / "config" / "jetson_nano_deployment"
    sensor = parse_kv(reports / "JETSON_NANO_SENSOR_TOPIC_DETECTION_V1.md")
    ros_env = parse_kv(reports / "JETSON_NANO_ROS_ENV_V1.md")
    ros_graph = parse_kv(reports / "JETSON_NANO_ROS_GRAPH_V1.md")
    tf_json_path = reports / "JETSON_NANO_TF_TREE_DETECTION_V1.json"
    tf_data = {}
    if tf_json_path.exists():
        try:
            tf_data = json.loads(tf_json_path.read_text(encoding="utf-8"))
        except Exception:
            tf_data = {}

    scan_topic = sensor.get("scan_topic", "CHANGE_ME")
    odom_topic = sensor.get("odom_topic", "CHANGE_ME")
    cmd_vel_topic = sensor.get("cmd_vel_topic", "CHANGE_ME")
    base_frame = tf_data.get("selected_base_frame") or sensor.get("odom_child_frame_id", "CHANGE_ME")
    laser_frame = tf_data.get("selected_laser_frame") or sensor.get("scan_frame_id", "CHANGE_ME")
    if base_frame in ("UNKNOWN", "", None):
        base_frame = "CHANGE_ME"
    if laser_frame in ("UNKNOWN", "", None):
        laser_frame = "CHANGE_ME"

    scan_ok = sensor.get("scan_topic_detected") == "YES" and scan_topic != "CHANGE_ME"
    odom_ok = sensor.get("odom_topic_detected") == "YES" and odom_topic != "CHANGE_ME"
    ros_ok = ros_env.get("ros2_available") == "YES" and ros_env.get("ros_distro") in ("humble", "ROS2_HUMBLE")
    tf_visible = ros_graph.get("tf_visible") == "YES"
    tf_static_visible = ros_graph.get("tf_static_visible") == "YES"
    odom_base_ok = tf_data.get("odom_to_base") == "PASS"
    base_laser_ok = tf_data.get("base_to_laser") == "PASS"

    missing = []
    if not ros_ok:
        missing.append("ros2_humble")
    if not scan_ok:
        missing.append("scan_laserscan")
    if not odom_ok:
        missing.append("odom_odometry")
    if not tf_visible:
        missing.append("tf")
    if not tf_static_visible:
        missing.append("tf_static")
    if not odom_base_ok:
        missing.append("odom_to_base_tf")
    if not base_laser_ok:
        missing.append("base_to_laser_tf")

    ready = "YES" if not missing else "NO"
    result = "PASS" if ready == "YES" else ("PARTIAL" if scan_ok or odom_ok or ros_ok else "FAIL")
    blockers = ",".join(missing) if missing else "NONE"

    write(
        config / "generated_jetson_topic_mapping_v1.yaml",
        "\n".join(
            [
                "ros:",
                '  distro: "humble"',
                f"  ros_domain_id: {yaml_quote(ros_env.get('ros_domain_id', 'CHANGE_ME'))}",
                f"  rmw_implementation: {yaml_quote(ros_env.get('rmw_implementation', 'CHANGE_ME'))}",
                f"  ros_localhost_only: {yaml_quote(ros_env.get('ros_localhost_only', 'CHANGE_ME'))}",
                "topics:",
                f"  scan: {yaml_quote(scan_topic)}",
                f"  odom: {yaml_quote(odom_topic)}",
                f"  imu: {yaml_quote(sensor.get('imu_topic', 'CHANGE_ME'))}",
                '  cmd_vel_nav: "/cmd_vel_nav"',
                '  cmd_vel_safe: "/cmd_vel_safe"',
                f"  cmd_vel_base: {yaml_quote(cmd_vel_topic)}",
                '  tf: "/tf"',
                '  tf_static: "/tf_static"',
                '  map: "/map"',
                "",
            ]
        ),
    )

    write(
        config / "generated_jetson_frames_v1.yaml",
        "\n".join(
            [
                "frames:",
                '  map: "map"',
                '  odom: "odom"',
                f"  base_link: {yaml_quote(base_frame)}",
                f"  base_footprint: {yaml_quote(base_frame)}",
                f"  laser: {yaml_quote(laser_frame)}",
                f"  camera_link: {yaml_quote(tf_data.get('selected_camera_frame', 'CHANGE_ME'))}",
                f"  imu_link: {yaml_quote(tf_data.get('selected_imu_frame', 'CHANGE_ME'))}",
                "tf_status:",
                f"  odom_to_base: {yaml_quote(tf_data.get('odom_to_base', 'NOT_FOUND'))}",
                f"  base_to_laser: {yaml_quote(tf_data.get('base_to_laser', 'NOT_FOUND'))}",
                f"  map_to_odom: {yaml_quote(tf_data.get('map_to_odom', 'OPTIONAL_MISSING'))}",
                "",
            ]
        ),
    )

    write(
        config / "generated_jetson_safety_gate_v1.yaml",
        "\n".join(
            [
                "active_control_enabled: false",
                "publish_cmd_vel: false",
                "use_sim_time: false",
                "initial_max_linear_x: 0.05",
                "initial_max_angular_z: 0.2",
                "require_hardware_estop: true",
                "require_deadman: true",
                "require_cmd_vel_mux: true",
                "require_collision_monitor: true",
                "ready_for_active_control: false",
                "",
            ]
        ),
    )

    write(
        config / "generated_jetson_real_robot_profile_v1.yaml",
        "\n".join(
            [
                "profile:",
                '  target: "Jetson_Nano_real_robot_readonly_v1"',
                "  use_sim_time: false",
                "  active_control_enabled: false",
                "  publish_cmd_vel: false",
                f"  ready_for_p3_slam_dry_run: {yaml_quote(ready)}",
                f"  missing_required_items: {yaml_quote(blockers)}",
                "topics:",
                f"  scan: {yaml_quote(scan_topic)}",
                f"  odom: {yaml_quote(odom_topic)}",
                f"  cmd_vel: {yaml_quote(cmd_vel_topic)}",
                "frames:",
                f"  base: {yaml_quote(base_frame)}",
                f"  laser: {yaml_quote(laser_frame)}",
                "safety:",
                "  nav2_dry_run_only: true",
                "  active_control_ready: false",
                "",
            ]
        ),
    )

    report = reports / "JETSON_NANO_REAL_PROFILE_GENERATION_V1.md"
    write(
        report,
        "\n".join(
            [
                "# Jetson Nano Real Profile Generation V1",
                "",
                "JETSON_NANO_REAL_PROFILE_GENERATION_V1",
                "profile_created=YES",
                "use_sim_time=false",
                "active_control_enabled=false",
                "publish_cmd_vel=false",
                f"scan_topic={scan_topic}",
                f"odom_topic={odom_topic}",
                f"base_frame={base_frame}",
                f"laser_frame={laser_frame}",
                f"cmd_vel_topic={cmd_vel_topic}",
                f"ready_for_p3_slam_dry_run={ready}",
                f"missing_required_items={blockers}",
                f"profile_generation_result={result}",
                "",
                "Generated files:",
                "",
                "- config/jetson_nano_deployment/generated_jetson_real_robot_profile_v1.yaml",
                "- config/jetson_nano_deployment/generated_jetson_topic_mapping_v1.yaml",
                "- config/jetson_nano_deployment/generated_jetson_frames_v1.yaml",
                "- config/jetson_nano_deployment/generated_jetson_safety_gate_v1.yaml",
                "",
            ]
        ),
    )

    next_stage = "P3_JETSON_SLAM_DRY_RUN" if ready == "YES" else "FIX_SENSOR_DRIVER_TOPIC_TF_ODOM"
    decision_status = "PASS" if ready == "YES" else "PARTIAL"
    decision = reports / "JETSON_NANO_NEXT_STAGE_DECISION_V1.md"
    write(
        decision,
        "\n".join(
            [
                "# Jetson Nano Next Stage Decision V1",
                "",
                "JETSON_NANO_NEXT_STAGE_DECISION_V1",
                f"ready_for_p3_slam_dry_run={ready}",
                "ready_for_nav2_dry_run=NO",
                "ready_for_active_control=NO",
                f"main_blockers={blockers}",
                f"recommended_next_stage={next_stage}",
                f"final_status={decision_status}",
                "",
                "Active control remains blocked in all cases. P3 SLAM dry-run must not publish real velocity commands.",
                "",
            ]
        ),
    )

    run_dir_text = os.environ.get("JETSON_NANO_RUN_DIR", "")
    if run_dir_text:
        run_dir = Path(run_dir_text)
        run_dir.mkdir(parents=True, exist_ok=True)
        for src in [report, decision]:
            if src.exists():
                (run_dir / src.name).write_bytes(src.read_bytes())
    print(f"report={report}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
