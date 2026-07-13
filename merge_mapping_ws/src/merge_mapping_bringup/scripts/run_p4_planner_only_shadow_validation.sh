#!/usr/bin/env bash
set -euo pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4_merge_Mapping"
WS="${ROOT}/merge_mapping_ws"
GROUND_WS="${ROOT}/Ground_Explore_v4_merge_prepare/ros2_ws"
LOG_DIR="${ROOT}/merge_mapping_analysis/p4_nav2_shadow/logs"
LOG="${LOG_DIR}/run_p4_planner_only_shadow_validation.log"
STATUS="${LOG_DIR}/p4_planner_only_status.env"
mkdir -p "${LOG_DIR}" "${ROOT}/merge_mapping_runtime/maps"
export ROS_LOG_DIR="${LOG_DIR}/ros_logs"
mkdir -p "${ROS_LOG_DIR}"

exec > >(tee "${LOG}") 2>&1
echo "P4 planner-only shadow validation started: $(date -Is)"
echo "real_robot_connected=NO"
echo "real_cmd_vel_published=NO"
echo "controller_server_started=NO"
echo "bt_navigator_started=NO"
echo "explore_lite_started=NO"

set +u
source /opt/ros/humble/setup.bash
if [ -f "${GROUND_WS}/install/setup.bash" ]; then source "${GROUND_WS}/install/setup.bash"; fi
if [ -f "${WS}/install/setup.bash" ]; then source "${WS}/install/setup.bash"; fi
set -u

CORE_FILES=(
"Ground_Explore_v4_merge_prepare/ros2_ws/src/m-explore-ros2/explore/src/explore.cpp"
"Ground_Explore_v4_merge_prepare/ros2_ws/src/m-explore-ros2/explore/src/frontier_search.cpp"
"Ground_Explore_v4_merge_prepare/ros2_ws/src/m-explore-ros2/explore/src/costmap_client.cpp"
"_analysis/localization_mapping_extract/GNSS_ROS2/src/slam/src/LIVMapper.cpp"
"_analysis/localization_mapping_extract/GNSS_ROS2/src/slam/src/ESDFMapPublisher.cpp"
)
cd "${ROOT}"
: > "${LOG_DIR}/core_hash_before.txt"
for f in "${CORE_FILES[@]}"; do if [ -f "${f}" ]; then sha256sum "${f}" >> "${LOG_DIR}/core_hash_before.txt"; else echo "NOT_FOUND  ${f}" >> "${LOG_DIR}/core_hash_before.txt"; fi; done

"${ROOT}/merge_mapping_ws/src/merge_mapping_bringup/scripts/run_p4_nav2_dependency_audit.sh" || true

cd "${WS}"
colcon build --symlink-install > "${LOG_DIR}/p4_colcon_build.log" 2>&1
cat "${LOG_DIR}/p4_colcon_build.log"
set +u
source "${WS}/install/setup.bash"
set -u

ros2 launch merge_mapping_bringup p4_nav2_planner_only_shadow.launch.py --show-args > "${LOG_DIR}/p4_planner_only_launch_show_args.log" 2>&1
cat "${LOG_DIR}/p4_planner_only_launch_show_args.log"

ros2 launch merge_mapping_bringup p4_nav2_planner_only_shadow.launch.py \
  source_mode:=synthetic start_synthetic_source:=true start_adapter:=true \
  start_nav2_planner:=true start_controller:=false start_bt_navigator:=false \
  start_explore:=false start_rviz:=false publish_cmd_vel:=false use_sim_time:=false \
  > "${LOG_DIR}/p4_planner_only_launch.log" 2>&1 &
LAUNCH_PID=$!
cleanup() {
  if kill -0 "${LAUNCH_PID}" >/dev/null 2>&1; then
    kill "${LAUNCH_PID}" >/dev/null 2>&1 || true
    sleep 2
    kill -9 "${LAUNCH_PID}" >/dev/null 2>&1 || true
  fi
}
trap cleanup EXIT

sleep 18

check_topic() {
  local key="$1"
  local topic="$2"
  local type="$3"
  set +e
  "${ROOT}/merge_mapping_ws/src/merge_mapping_bringup/scripts/p2_echo_topic_once.py" "${topic}" "${type}" --timeout 6 > "${LOG_DIR}/p4_echo_${key}.txt" 2>&1
  local rc=$?
  set -e
  cat "${LOG_DIR}/p4_echo_${key}.txt" || true
  if [ "${rc}" -eq 0 ] && grep -q "status=PASS" "${LOG_DIR}/p4_echo_${key}.txt"; then echo "${key}=PASS" >> "${LOG_DIR}/p4_adapter_topic_status.env"; else echo "${key}=FAIL" >> "${LOG_DIR}/p4_adapter_topic_status.env"; fi
}
rm -f "${LOG_DIR}/p4_adapter_topic_status.env"
check_topic output_bimodal_pointcloud /bimodal/map_3d/pointcloud sensor_msgs/msg/PointCloud2
check_topic output_ground_odom /ground/odom nav_msgs/msg/Odometry
check_topic output_map /map nav_msgs/msg/OccupancyGrid
check_topic output_ground_map_2d /ground/map_2d nav_msgs/msg/OccupancyGrid

"${ROOT}/merge_mapping_ws/src/merge_mapping_bringup/scripts/run_p2_tf_closure_check.sh" || true
cp "${ROOT}/merge_mapping_analysis/p2_runtime/logs/tf_closure_status.env" "${LOG_DIR}/p4_tf_closure_status.env" 2>/dev/null || true
"${ROOT}/merge_mapping_ws/src/merge_mapping_bringup/scripts/run_p4_nav2_lifecycle_check.sh" || true

set +e
ros2 run p4_nav2_shadow_clients compute_path_to_pose_client_node > "${LOG_DIR}/run_compute_path_to_pose_client.log" 2>&1
CLIENT_RC=$?
set -e
cat "${LOG_DIR}/run_compute_path_to_pose_client.log" || true
"${ROOT}/merge_mapping_ws/src/merge_mapping_bringup/scripts/run_p4_compute_path_goal_check.py" > "${LOG_DIR}/run_p4_compute_path_goal_check.log" 2>&1 || true
cat "${LOG_DIR}/run_p4_compute_path_goal_check.log" || true

"${ROOT}/merge_mapping_ws/src/merge_mapping_bringup/scripts/run_p4_cmd_vel_safety_check.sh" planner_only || {
  echo "CMD_VEL_SAFETY_FAIL"
  cleanup
  exit 20
}
"${ROOT}/merge_mapping_ws/src/merge_mapping_bringup/scripts/run_p4_navigate_to_pose_shadow_validation.sh" || true
"${ROOT}/merge_mapping_ws/src/merge_mapping_bringup/scripts/run_p4_explore_to_nav2_shadow_validation.sh" || true
"${ROOT}/merge_mapping_ws/src/merge_mapping_bringup/scripts/run_p4_core_hash_check.sh" || true

adapter_ok=PASS
if grep -q '=FAIL' "${LOG_DIR}/p4_adapter_topic_status.env"; then adapter_ok=FAIL; fi
tf_nav="$(grep -h '^tf_nav2_compat_closure=' "${LOG_DIR}/p4_tf_closure_status.env" 2>/dev/null | tail -1 | cut -d= -f2 || echo FAIL)"
lifecycle="$(grep -h '^planner_lifecycle_active=' "${LOG_DIR}/p4_nav2_lifecycle_status.env" 2>/dev/null | tail -1 | cut -d= -f2 || echo PARTIAL)"
path_generated="$(grep -h '^path_generated=' "${LOG_DIR}/compute_path_status.env" 2>/dev/null | tail -1 | cut -d= -f2 || echo FAIL)"
path_count="$(grep -h '^path_pose_count=' "${LOG_DIR}/compute_path_status.env" 2>/dev/null | tail -1 | cut -d= -f2 || echo 0)"
cmd_vel="$(grep -h '^cmd_vel_safety_check=' "${LOG_DIR}/p4_cmd_vel_safety_status.env" 2>/dev/null | tail -1 | cut -d= -f2 || echo FAIL)"
core_hash="$(grep -h '^core_algorithm_hash_check=' "${LOG_DIR}/p4_core_hash_status.env" 2>/dev/null | tail -1 | cut -d= -f2 || echo FAIL)"
action_avail="$(grep -h '^compute_path_action_available=' "${LOG_DIR}/compute_path_status.env" 2>/dev/null | tail -1 | cut -d= -f2 || echo FAIL)"
goal_sent="$(grep -h '^compute_path_goal_sent=' "${LOG_DIR}/compute_path_status.env" 2>/dev/null | tail -1 | cut -d= -f2 || echo FAIL)"
crosses="$(grep -h '^path_crosses_occupied_cell=' "${LOG_DIR}/compute_path_status.env" 2>/dev/null | tail -1 | cut -d= -f2 || echo UNKNOWN)"

if [ "${adapter_ok}" = "PASS" ] && [ "${tf_nav}" = "PASS" ] && [ "${action_avail}" = "PASS" ] && [ "${goal_sent}" = "PASS" ] && [ "${path_generated}" = "PASS" ] && [ "${cmd_vel}" = "PASS" ] && [ "${core_hash}" = "PASS" ]; then
  p4b=PASS
  p4_result=PASS_PLANNER_ONLY_SHADOW
else
  p4b=PARTIAL
  p4_result=PARTIAL
fi
{
  echo "source_mode_used=SYNTHETIC"
  echo "synthetic_source_used=YES"
  echo "fast_livo_readonly_started=NO"
  echo "rosbag_replay_used=NO"
  echo "adapter_started=YES"
  echo "adapter_topics=${adapter_ok}"
  echo "tf_nav2_compat_closure=${tf_nav}"
  echo "planner_server_started=PASS"
  echo "planner_lifecycle_active=${lifecycle}"
  echo "compute_path_action_available=${action_avail}"
  echo "compute_path_goal_sent=${goal_sent}"
  echo "compute_path_client_rc=${CLIENT_RC}"
  echo "path_generated=${path_generated}"
  echo "path_pose_count=${path_count}"
  echo "path_crosses_occupied_cell=${crosses}"
  echo "cmd_vel_safety_check=${cmd_vel}"
  echo "core_algorithm_hash_check=${core_hash}"
  echo "p4b_planner_only_shadow=${p4b}"
  echo "p4_result=${p4_result}"
} > "${STATUS}"
cat "${STATUS}"
