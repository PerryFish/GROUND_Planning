#!/usr/bin/env bash
set -euo pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4_merge_Mapping"
WS="${ROOT}/merge_mapping_ws"
LOG_DIR="${ROOT}/merge_mapping_analysis/p1_bridge/logs"
mkdir -p "${LOG_DIR}"
LOG="${LOG_DIR}/run_ground_mapping_adapter_readonly_probe.log"
export ROS_LOG_DIR="${LOG_DIR}/ros_logs"
export COLCON_TRACE="${COLCON_TRACE:-}"
mkdir -p "${ROS_LOG_DIR}"

{
  echo "P1 readonly probe started: $(date -Is)"
  echo "real_robot_connected=NO"
  echo "real_cmd_vel_published=NO"
  echo "gazebo_long_run_performed=NO"
  echo "rviz_long_run_performed=NO"
  cd "${WS}"
  if [ ! -f install/setup.bash ]; then
    echo "install/setup.bash not found; run run_p1_build.sh first"
    exit 2
  fi
  set +u
  # shellcheck disable=SC1091
  source install/setup.bash
  set -u
  timeout 8s ros2 launch merge_mapping_bringup ground_mapping_bridge_readonly.launch.py \
    readonly_probe:=true publish_cmd_vel:=false || status=$?
  status=${status:-0}
  if [ "${status}" -ne 0 ] && [ "${status}" -ne 124 ]; then
    echo "readonly probe failed with status ${status}"
    exit "${status}"
  fi
  echo "readonly probe completed or timed out as expected with status ${status}"
} 2>&1 | tee "${LOG}"
