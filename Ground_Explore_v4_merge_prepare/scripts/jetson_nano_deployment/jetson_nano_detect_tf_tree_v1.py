#!/usr/bin/env python3
import json
import os
import time
from pathlib import Path


BASE_CANDIDATES = ["base_link", "base_footprint", "base", "chassis", "robot_base"]
LASER_CANDIDATES = ["laser", "base_scan", "laser_frame", "lidar", "lidar_frame", "rplidar_link"]
CAMERA_CANDIDATES = ["camera_link", "stereo_camera", "left_camera_frame", "right_camera_frame", "camera_left", "camera_right"]
IMU_CANDIDATES = ["imu", "imu_link"]


def root_dir() -> Path:
    return Path(__file__).resolve().parents[2]


def write_outputs(report_dir: Path, data: dict) -> None:
    report_dir.mkdir(parents=True, exist_ok=True)
    json_path = report_dir / "JETSON_NANO_TF_TREE_DETECTION_V1.json"
    md_path = report_dir / "JETSON_NANO_TF_TREE_DETECTION_V1.md"
    json_path.write_text(json.dumps(data, indent=2, sort_keys=True) + "\n", encoding="utf-8")
    md_path.write_text(
        "\n".join(
            [
                "# Jetson Nano TF Tree Detection V1",
                "",
                "JETSON_NANO_TF_TREE_DETECTION_V1",
                f"odom_to_base={data.get('odom_to_base', 'NOT_FOUND')}",
                f"selected_base_frame={data.get('selected_base_frame', 'CHANGE_ME')}",
                f"base_to_laser={data.get('base_to_laser', 'NOT_FOUND')}",
                f"selected_laser_frame={data.get('selected_laser_frame', 'CHANGE_ME')}",
                f"base_to_camera={data.get('base_to_camera', 'OPTIONAL_MISSING')}",
                f"selected_camera_frame={data.get('selected_camera_frame', 'CHANGE_ME')}",
                f"base_to_imu={data.get('base_to_imu', 'OPTIONAL_MISSING')}",
                f"selected_imu_frame={data.get('selected_imu_frame', 'CHANGE_ME')}",
                f"map_to_odom={data.get('map_to_odom', 'OPTIONAL_MISSING')}",
                f"tf_tree_result={data.get('tf_tree_result', 'NOT_RUNNING')}",
                "",
                "## Safety",
                "",
                "This detector only listens to TF. It does not publish velocity commands and does not start Nav2, SLAM, explore_lite, Gazebo, or RViz.",
                "",
                "## Frames",
                "",
                "```text",
                data.get("frames_text", ""),
                "```",
                "",
            ]
        ),
        encoding="utf-8",
    )


def can_transform(buffer, target: str, source: str, rclpy_module) -> bool:
    try:
        return bool(buffer.can_transform(target, source, rclpy_module.time.Time()))
    except Exception:
        return False


def first_transform(buffer, target: str, sources, rclpy_module):
    for source in sources:
        if can_transform(buffer, target, source, rclpy_module):
            return "PASS", source
    return "NOT_FOUND", "CHANGE_ME"


def main() -> int:
    root = root_dir()
    report_dir = root / "reports" / "jetson_nano_deployment"
    run_dir = os.environ.get("JETSON_NANO_RUN_DIR", "")
    data = {
        "odom_to_base": "NOT_RUNNING",
        "selected_base_frame": "CHANGE_ME",
        "base_to_laser": "NOT_FOUND",
        "selected_laser_frame": "CHANGE_ME",
        "base_to_camera": "OPTIONAL_MISSING",
        "selected_camera_frame": "CHANGE_ME",
        "base_to_imu": "OPTIONAL_MISSING",
        "selected_imu_frame": "CHANGE_ME",
        "map_to_odom": "OPTIONAL_MISSING",
        "tf_tree_result": "NOT_RUNNING",
        "frames_text": "",
    }
    try:
        import rclpy
        from rclpy.node import Node
        from tf2_ros import Buffer, TransformListener
    except Exception as exc:
        data["error"] = f"import_failed: {exc}"
        write_outputs(report_dir, data)
        if run_dir:
            Path(run_dir).mkdir(parents=True, exist_ok=True)
            for name in ["JETSON_NANO_TF_TREE_DETECTION_V1.json", "JETSON_NANO_TF_TREE_DETECTION_V1.md"]:
                src = report_dir / name
                if src.exists():
                    (Path(run_dir) / name).write_bytes(src.read_bytes())
        return 0

    rclpy.init(args=None)
    node = Node("jetson_nano_tf_tree_readonly_detector_v1")
    buffer = Buffer()
    TransformListener(buffer, node, spin_thread=True)
    end_time = time.time() + 10.0
    while time.time() < end_time:
        rclpy.spin_once(node, timeout_sec=0.1)

    try:
        data["frames_text"] = buffer.all_frames_as_yaml()
    except Exception as exc:
        data["frames_text"] = f"frames_unavailable: {exc}"

    odom_status, base_frame = first_transform(buffer, "odom", BASE_CANDIDATES, rclpy)
    data["odom_to_base"] = odom_status
    data["selected_base_frame"] = base_frame

    if base_frame != "CHANGE_ME":
        laser_status, laser_frame = first_transform(buffer, base_frame, LASER_CANDIDATES, rclpy)
        camera_status, camera_frame = first_transform(buffer, base_frame, CAMERA_CANDIDATES, rclpy)
        imu_status, imu_frame = first_transform(buffer, base_frame, IMU_CANDIDATES, rclpy)
        data["base_to_laser"] = laser_status
        data["selected_laser_frame"] = laser_frame
        data["base_to_camera"] = camera_status if camera_status == "PASS" else "OPTIONAL_MISSING"
        data["selected_camera_frame"] = camera_frame
        data["base_to_imu"] = imu_status if imu_status == "PASS" else "OPTIONAL_MISSING"
        data["selected_imu_frame"] = imu_frame

    data["map_to_odom"] = "PASS" if can_transform(buffer, "map", "odom", rclpy) else "OPTIONAL_MISSING"
    if data["odom_to_base"] == "PASS" and data["base_to_laser"] == "PASS":
        data["tf_tree_result"] = "PASS"
    elif data["odom_to_base"] == "PASS" or data["base_to_laser"] == "PASS":
        data["tf_tree_result"] = "PARTIAL"
    else:
        data["tf_tree_result"] = "FAIL"

    node.destroy_node()
    rclpy.shutdown()
    write_outputs(report_dir, data)
    if run_dir:
        Path(run_dir).mkdir(parents=True, exist_ok=True)
        for name in ["JETSON_NANO_TF_TREE_DETECTION_V1.json", "JETSON_NANO_TF_TREE_DETECTION_V1.md"]:
            src = report_dir / name
            if src.exists():
                (Path(run_dir) / name).write_bytes(src.read_bytes())
    print(f"report={report_dir / 'JETSON_NANO_TF_TREE_DETECTION_V1.md'}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

