#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LATEST="${ROOT}/test-log/latest"
RUN_DIR="${1:-${GROUND_EXPLORE_RUN_DIR:-${LATEST}}}"
if [ -L "${RUN_DIR}" ]; then RUN_DIR="$(readlink -f "${RUN_DIR}")"; fi
[ -d "${RUN_DIR}" ] || mkdir -p "${RUN_DIR}"
PKG="${ROOT}/latest_persistent_interactive_rviz_return_home_v8_14_package.tar.gz"
FINAL_SUMMARY="${RUN_DIR}/PERSISTENT_INTERACTIVE_RVIZ_RETURN_HOME_V8_14_FINAL_SUMMARY.md"
STAGE="${ROOT}/test-log/debug_package_manifest/persistent_interactive_rviz_return_home_v8_14_$(basename "${RUN_DIR}")"
mkdir -p "${RUN_DIR}/logs" "${ROOT}/test-log/debug_package_manifest"

git -C "${ROOT}" status --short >"${RUN_DIR}/git_status_v8_14.txt" 2>&1 || true
git -C "${ROOT}" diff >"${RUN_DIR}/git_diff_v8_14.patch" 2>&1 || true
ROS_DOMAIN_ID="${ROS_DOMAIN_ID:-${GROUND_EXPLORE_ROS_DOMAIN_ID:-188}}" ROS_LOCALHOST_ONLY="${ROS_LOCALHOST_ONLY:-1}" timeout 8 ros2 node list >"${RUN_DIR}/ros2_nodes_final_v8_14.txt" 2>&1 || true
ROS_DOMAIN_ID="${ROS_DOMAIN_ID:-${GROUND_EXPLORE_ROS_DOMAIN_ID:-188}}" ROS_LOCALHOST_ONLY="${ROS_LOCALHOST_ONLY:-1}" timeout 8 ros2 service list >"${RUN_DIR}/ros2_services_final_v8_14.txt" 2>&1 || true
ROS_DOMAIN_ID="${ROS_DOMAIN_ID:-${GROUND_EXPLORE_ROS_DOMAIN_ID:-188}}" ROS_LOCALHOST_ONLY="${ROS_LOCALHOST_ONLY:-1}" timeout 8 ros2 topic list >"${RUN_DIR}/ros2_topics_final_v8_14.txt" 2>&1 || true
ROS_DOMAIN_ID="${ROS_DOMAIN_ID:-${GROUND_EXPLORE_ROS_DOMAIN_ID:-188}}" ROS_LOCALHOST_ONLY="${ROS_LOCALHOST_ONLY:-1}" timeout 8 ros2 action list >"${RUN_DIR}/ros2_actions_final_v8_14.txt" 2>&1 || true

if [ ! -s "${FINAL_SUMMARY}" ]; then
  cat >"${FINAL_SUMMARY}" <<EOF
# Persistent Interactive RViz Return Home V8.14 Final Summary

generated_at=$(date -Is)
run_dir=${RUN_DIR}

GROUND_EXPLORE_V4_V8_14_PERSISTENT_INTERACTIVE_RVIZ_RETURN_HOME_SUMMARY
root=${ROOT}
log_dir=${RUN_DIR}
debug_package=${PKG}
run_started=YES
v8_13_audited=UNKNOWN
v8_13_explore_pass=UNKNOWN
selected_ros_domain_id=UNKNOWN
gazebo_started_once=UNKNOWN
stable_lock=UNKNOWN
selected_pose=UNKNOWN
slam_started=UNKNOWN
map_odom_ready=UNKNOWN
nav2_params_validation=UNKNOWN
nav2_ready=UNKNOWN
manual_goal_test=UNKNOWN
manual_odom_distance_m=UNKNOWN
rviz_started=UNKNOWN
rviz_mode=UNKNOWN
rviz_interactive_view=UNKNOWN
rviz_config_used=UNKNOWN
rviz_pid=UNKNOWN
rviz_keepalive_started=UNKNOWN
rviz_restart_count=UNKNOWN
rviz_final_alive=UNKNOWN
rviz_user_zoom_rotate_supported=UNKNOWN
explore_lite_started=UNKNOWN
frontier_or_goal_count=UNKNOWN
path_count=UNKNOWN
cmd_vel_nonzero_count=UNKNOWN
explore_odom_distance_m=UNKNOWN
explore_execution_result=UNKNOWN
explore_completion_reason=UNKNOWN
return_home_attempted=UNKNOWN
return_home_result=UNKNOWN
return_home_goal_accepted=UNKNOWN
return_home_cmd_vel_seen=UNKNOWN
return_home_odom_distance_m=UNKNOWN
distance_to_home_start=UNKNOWN
distance_to_home_end=UNKNOWN
final_visual_hold_started=UNKNOWN
final_visual_hold_sec=UNKNOWN
processes_left_running=UNKNOWN
emergency_stop_command=cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/emergency_stop_ground_v8_14.sh
interrupted=UNKNOWN
final_status=FAIL
failure_class=FINAL_SUMMARY_RECOVERED_BY_EXPORT
user_next_file=${FINAL_SUMMARY}
fallback_upload=${PKG}
EOF
fi

rm -rf "${STAGE}"
mkdir -p "${STAGE}/run" "${STAGE}/reports" "${STAGE}/scripts" "${STAGE}/launch" "${STAGE}/config" "${STAGE}/rviz"
cp -a "${RUN_DIR}/." "${STAGE}/run/" 2>/dev/null || true
cp -a "${ROOT}/reports/." "${STAGE}/reports/" 2>/dev/null || true
for f in \
  host_run_persistent_interactive_rviz_return_home_v8_14.sh \
  host_run_visual_planning_explore_v8_14.sh \
  audit_v8_13_visual_and_return_home_v8_14.sh \
  generate_interactive_rviz_config_v8_14.py \
  start_rviz_interactive_persistent_v8_14.sh \
  monitor_rviz_keepalive_v8_14.sh \
  final_visual_hold_v8_14.sh \
  return_home_nav2_v8_14.py \
  monitor_explore_execution_v8_14.py \
  run_explore_lite_nav2_v8_14.sh \
  export_persistent_interactive_rviz_return_home_v8_14_package.sh \
  emergency_stop_ground_v8_14.sh \
  select_clean_ros_domain_v8_13.sh \
  check_ros_graph_quarantine_v8_13.sh \
  start_gazebo_robust_gate_v8_13.sh \
  generate_nav2_runtime_params_v8_9.py \
  validate_nav2_params_v8_9.py \
  start_nav2_background_v8_9.sh \
  check_nav2_lifecycle_observe_only_v8_13.py \
  check_tf_sanity_v8_13.py \
  send_short_nav2_goal_v8_13.py \
  fallback_frontier_nav2_driver_v8_13.py \
  search_domain_consistent_stable_lock_pose_v8_6.sh \
  evaluate_tb3_domain_consistent_pose_v8_6.py \
  source_safe_env_setup_v8_5.sh \
  self_safe_preclean_ground_v8_5.sh \
  generate_explore_lite_runtime_v8_10.py \
  clear_nav2_costmaps_v8_10.sh \
  check_nav2_execution_health_v8_10.py; do
  [ -r "${ROOT}/scripts/${f}" ] && cp -a "${ROOT}/scripts/${f}" "${STAGE}/scripts/" 2>/dev/null || true
done
cp -a "${ROOT}/launch/." "${STAGE}/launch/" 2>/dev/null || true
cp -a "${ROOT}/config/." "${STAGE}/config/" 2>/dev/null || true
cp -a "${ROOT}/rviz/." "${STAGE}/rviz/" 2>/dev/null || true
included_files_count="$(find "${STAGE}" -type f 2>/dev/null | wc -l | tr -d ' ')"
cat >"${STAGE}/package_manifest.md" <<EOF
# Persistent Interactive RViz Return Home V8.14 Package Manifest

RUN_DIR=${RUN_DIR}
tar_gz_path=${PKG}
final_summary=${FINAL_SUMMARY}
console=${RUN_DIR}/console_v8_14.log
stage_timeline=${RUN_DIR}/STAGE_TIMELINE_V8_14.md
included_files_count=${included_files_count}
package_created_at=$(date -Is)
EOF
cp "${STAGE}/package_manifest.md" "${RUN_DIR}/package_manifest.md" 2>/dev/null || true
tar -C "$(dirname "${STAGE}")" -czf "${PKG}" "$(basename "${STAGE}")" || true
echo "package=${PKG}"
echo "manifest=${RUN_DIR}/package_manifest.md"
