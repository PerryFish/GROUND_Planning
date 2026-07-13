#!/usr/bin/env bash
set -euo pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4_merge_Mapping"
WS="${ROOT}/merge_mapping_ws"
GROUND_WS="${ROOT}/Ground_Explore_v4_merge_prepare/ros2_ws"
LOG_DIR="${ROOT}/merge_mapping_analysis/p3_ground_explore_readonly/logs"
LOG="${LOG_DIR}/run_p3_ground_explore_goal_only.log"
STATUS="${LOG_DIR}/p3_goal_only_status.env"
GOAL_LOG="${LOG_DIR}/nav2_shadow_goals.jsonl"
mkdir -p "${LOG_DIR}" "${ROOT}/merge_mapping_runtime/maps"
export ROS_LOG_DIR="${LOG_DIR}/ros_logs"
mkdir -p "${ROS_LOG_DIR}"

exec > >(tee "${LOG}") 2>&1
echo "P3 ground explore goal-only readonly started: $(date -Is)"
echo "real_robot_connected=NO"
echo "real_cmd_vel_published=NO"
echo "nav2_full_stack_started=NO"
echo "gazebo_long_run_performed=NO"
echo "rviz_long_run_performed=NO"

set +u
# shellcheck disable=SC1091
source /opt/ros/humble/setup.bash
set -u
if [ -f "${GROUND_WS}/install/setup.bash" ]; then
  set +u
  # shellcheck disable=SC1091
  source "${GROUND_WS}/install/setup.bash"
  set -u
else
  echo "GROUND_EXPLORE_INSTALL_SETUP_NOT_FOUND"
fi
if [ -f "${WS}/install/setup.bash" ]; then
  set +u
  # shellcheck disable=SC1091
  source "${WS}/install/setup.bash"
  set -u
else
  echo "MERGE_MAPPING_INSTALL_SETUP_NOT_FOUND"
  exit 1
fi

rm -f "${GOAL_LOG}"
: > "${LOG_DIR}/p3_adapter_topic_status.env"

ros2 launch merge_mapping_bringup p3_ground_explore_goal_only_readonly.launch.py \
  source_mode:=synthetic start_synthetic_source:=true start_adapter:=true \
  start_explore:=true start_nav2_shadow_server:=true start_nav2_full_stack:=false \
  start_rviz:=false publish_cmd_vel:=false runtime_sec:=45 \
  > "${LOG_DIR}/p3_goal_only_launch.log" 2>&1 &
LAUNCH_PID=$!
cleanup() {
  if kill -0 "${LAUNCH_PID}" >/dev/null 2>&1; then
    kill "${LAUNCH_PID}" >/dev/null 2>&1 || true
    sleep 2
    kill -9 "${LAUNCH_PID}" >/dev/null 2>&1 || true
  fi
}
trap cleanup EXIT

sleep 45

echo "Checking adapter core topics"
check_topic() {
  local key="$1"
  local topic="$2"
  local type="$3"
  set +e
  "${ROOT}/merge_mapping_ws/src/merge_mapping_bringup/scripts/p2_echo_topic_once.py" "${topic}" "${type}" --timeout 6 > "${LOG_DIR}/p3_echo_${key}.txt" 2>&1
  local rc=$?
  set -e
  cat "${LOG_DIR}/p3_echo_${key}.txt" || true
  if [ "${rc}" -eq 0 ] && grep -q "status=PASS" "${LOG_DIR}/p3_echo_${key}.txt"; then
    echo "${key}=PASS" >> "${LOG_DIR}/p3_adapter_topic_status.env"
  else
    echo "${key}=FAIL" >> "${LOG_DIR}/p3_adapter_topic_status.env"
  fi
}
check_topic "output_bimodal_pointcloud" "/bimodal/map_3d/pointcloud" "sensor_msgs/msg/PointCloud2"
check_topic "output_ground_odom" "/ground/odom" "nav_msgs/msg/Odometry"
check_topic "output_compat_odom" "/odom" "nav_msgs/msg/Odometry"
check_topic "output_map" "/map" "nav_msgs/msg/OccupancyGrid"
check_topic "output_ground_map_2d" "/ground/map_2d" "nav_msgs/msg/OccupancyGrid"

echo "Checking TF closure"
"${ROOT}/merge_mapping_ws/src/merge_mapping_bringup/scripts/run_p2_tf_closure_check.sh" || true
cp "${ROOT}/merge_mapping_analysis/p2_runtime/logs/tf_closure_status.env" "${LOG_DIR}/p3_tf_closure_status.env" 2>/dev/null || true

echo "Checking derived map"
set +e
"${ROOT}/merge_mapping_ws/src/merge_mapping_bringup/scripts/p2_check_map_once.py" /map 8 > "${LOG_DIR}/p3_map_check.txt" 2>&1
MAP_RC=$?
"${ROOT}/merge_mapping_ws/src/merge_mapping_bringup/scripts/p2_check_map_once.py" /ground/map_2d 8 > "${LOG_DIR}/p3_ground_map_2d_check.txt" 2>&1
GROUND_MAP_RC=$?
set -e
cat "${LOG_DIR}/p3_map_check.txt" || true
cat "${LOG_DIR}/p3_ground_map_2d_check.txt" || true
if [ "${MAP_RC}" -eq 0 ] && [ "${GROUND_MAP_RC}" -eq 0 ]; then derived=PASS; elif [ "${MAP_RC}" -eq 0 ] || [ "${GROUND_MAP_RC}" -eq 0 ]; then derived=PARTIAL; else derived=FAIL; fi
echo "derived_2d_map_check=${derived}" > "${LOG_DIR}/p3_derived_map_status.env"

echo "Checking action goal capture"
"${ROOT}/merge_mapping_ws/src/merge_mapping_bringup/scripts/run_p3_action_goal_check.sh" || true
echo "Checking goal safety"
set +e
"${ROOT}/merge_mapping_ws/src/merge_mapping_bringup/scripts/run_p3_map_goal_safety_check.py" "${GOAL_LOG}" 8 > "${LOG_DIR}/run_p3_map_goal_safety_check.log" 2>&1
GOAL_SAFE_RC=$?
set -e
cat "${LOG_DIR}/run_p3_map_goal_safety_check.log" || true
echo "Checking explore evidence"
"${ROOT}/merge_mapping_ws/src/merge_mapping_bringup/scripts/run_p3_explore_topic_check.sh" || true
echo "Checking cmd_vel safety"
"${ROOT}/merge_mapping_ws/src/merge_mapping_bringup/scripts/run_p3_cmd_vel_safety_check.sh" || true
echo "Checking core hashes"
"${ROOT}/merge_mapping_ws/src/merge_mapping_bringup/scripts/run_p3_core_hash_check.sh" || true

adapter_ok=PASS
if grep -q '=FAIL' "${LOG_DIR}/p3_adapter_topic_status.env"; then adapter_ok=FAIL; fi
goal_status="$(grep -h '^explore_goal_captured=' "${LOG_DIR}/p3_action_goal_status.env" 2>/dev/null | tail -1 | cut -d= -f2 || echo FAIL)"
goal_safety="$(grep -h '^goal_safety_check=' "${LOG_DIR}/run_p3_map_goal_safety_check.log" 2>/dev/null | tail -1 | cut -d= -f2 || echo FAIL)"
cmd_vel="$(grep -h '^cmd_vel_safety_check=' "${LOG_DIR}/p3_cmd_vel_safety_status.env" 2>/dev/null | tail -1 | cut -d= -f2 || echo FAIL)"
core_hash="$(grep -h '^core_algorithm_hash_check=' "${LOG_DIR}/p3_core_hash_status.env" 2>/dev/null | tail -1 | cut -d= -f2 || echo FAIL)"
tf_nav="$(grep -h '^tf_nav2_compat_closure=' "${LOG_DIR}/p3_tf_closure_status.env" 2>/dev/null | tail -1 | cut -d= -f2 || echo FAIL)"
explore_started="$(grep -h '^p3_explore_lite_started=' "${LOG_DIR}/p3_explore_topic_status.env" 2>/dev/null | tail -1 | cut -d= -f2 || echo FAIL)"

if [ "${adapter_ok}" = "PASS" ] && [ "${derived}" = "PASS" ] && [ "${tf_nav}" = "PASS" ] && [ "${explore_started}" = "PASS" ] && [ "${goal_status}" = "PASS" ] && [ "${cmd_vel}" = "PASS" ] && [ "${core_hash}" = "PASS" ]; then
  result=PASS_GOAL_ONLY_READONLY
else
  result=PARTIAL
fi
{
  echo "source_mode_used=SYNTHETIC"
  echo "synthetic_source_used=YES"
  echo "adapter_started=YES"
  echo "adapter_topics=${adapter_ok}"
  echo "derived_2d_map_check=${derived}"
  echo "tf_nav2_compat_closure=${tf_nav}"
  echo "explore_lite_started=${explore_started}"
  echo "explore_goal_captured=${goal_status}"
  echo "goal_safety_check=${goal_safety}"
  echo "cmd_vel_safety_check=${cmd_vel}"
  echo "core_algorithm_hash_check=${core_hash}"
  echo "p3_result=${result}"
} > "${STATUS}"
cat "${STATUS}"
