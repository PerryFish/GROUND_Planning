#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LATEST="${ROOT}/test-log/latest"
RUN_DIR="${1:-${GROUND_EXPLORE_RUN_DIR:-${LATEST}}}"
if [ -L "${RUN_DIR}" ]; then RUN_DIR="$(readlink -f "${RUN_DIR}")"; fi
[ -d "${RUN_DIR}" ] || mkdir -p "${RUN_DIR}"
PKG="${ROOT}/latest_nav2_params_fix_rviz_recover_manual_explore_v8_9_package.tar.gz"
FINAL_SUMMARY="${RUN_DIR}/NAV2_PARAMS_FIX_RVIZ_RECOVER_MANUAL_EXPLORE_V8_9_FINAL_SUMMARY.md"
STAGE="${ROOT}/test-log/debug_package_manifest/nav2_params_fix_rviz_recover_manual_explore_v8_9_$(basename "${RUN_DIR}")"
mkdir -p "${RUN_DIR}/logs" "${ROOT}/test-log/debug_package_manifest"

git -C "${ROOT}" status --short >"${RUN_DIR}/git_status_v8_9.txt" 2>&1 || true
git -C "${ROOT}" diff >"${RUN_DIR}/git_diff_v8_9.patch" 2>&1 || true

if [ ! -s "${FINAL_SUMMARY}" ]; then
  cat >"${FINAL_SUMMARY}" <<EOF
# Nav2 Params Fix Rviz Recover Manual Explore V8.9 Final Summary

generated_at=$(date -Is)
run_dir=${RUN_DIR}

GROUND_EXPLORE_V4_V8_9_NAV2_PARAMS_FIX_RVIZ_RECOVER_MANUAL_EXPLORE_SUMMARY
root=${ROOT}
log_dir=${RUN_DIR}
debug_package=${PKG}
run_started=YES
v8_8_nav2_params_audited=UNKNOWN
controller_server_crash_root_cause=UNKNOWN
rviz_segfault_audited=UNKNOWN
rviz_resilient_mode=UNKNOWN
rviz_full_crashed=UNKNOWN
rviz_lightweight_started=UNKNOWN
nav2_params_source=UNKNOWN
nav2_params_generation=UNKNOWN
nav2_params_validation=UNKNOWN
controller_plugins_present=UNKNOWN
followpath_plugin_present=UNKNOWN
followpath_critics_present=UNKNOWN
dwb_critics_injected=UNKNOWN
planner_plugins_present=UNKNOWN
costmap_plugins_present=UNKNOWN
bt_plugins_preserved=UNKNOWN
nav2_background_start=UNKNOWN
nav2_launch_pid=NONE
nav2_launch_alive=UNKNOWN
nav2_ready_check_started=UNKNOWN
nav2_ready=UNKNOWN
domain_contract=UNKNOWN
main_ros_domain_id=UNKNOWN
gazebo_started_once=UNKNOWN
gazebo_restart_count=0
gzserver_pid=NONE
gzclient_pid=NONE
spawn_service=UNKNOWN
delete_service=UNKNOWN
stable_lock=UNKNOWN
selected_pose=NONE
physics_pass_mode=UNKNOWN
rviz_started=UNKNOWN
rviz_pid=NONE
slam_started=UNKNOWN
map_topic=UNKNOWN
map_metadata_topic=UNKNOWN
map_odom_ready=UNKNOWN
map_odom_z=UNKNOWN
map_odom_roll_deg=UNKNOWN
map_odom_pitch_deg=UNKNOWN
map_base_ready=UNKNOWN
nav2_base_frame=NONE
nav2_started=UNKNOWN
controller_server_active=UNKNOWN
planner_server_active=UNKNOWN
bt_navigator_active=UNKNOWN
behavior_server_active=UNKNOWN
navigate_to_pose_action=UNKNOWN
global_costmap_topic=UNKNOWN
local_costmap_topic=UNKNOWN
cmd_vel_topic=UNKNOWN
costmap_out_of_bounds_count=UNKNOWN
tf_error_count=UNKNOWN
manual_goal_test=SKIP
manual_goal_accepted=UNKNOWN
manual_path_seen=UNKNOWN
manual_cmd_vel_nonzero_seen=UNKNOWN
manual_odom_distance_m=0
explore_lite_test=SKIP
explore_node_started=UNKNOWN
frontier_or_goal_count=0
explore_goal_sent=UNKNOWN
explore_path_count=0
explore_cmd_vel_nonzero_count=0
explore_odom_distance_m=0
robot_flip_detected=UNKNOWN
non_destructive_failure_mode=YES
processes_left_running=YES
emergency_stop_command=cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/emergency_stop_ground_v8_9.sh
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
  host_run_nav2_params_fix_rviz_recover_manual_explore_v8_9.sh \
  host_run_visual_planning_explore_v8_9.sh \
  audit_v8_8_nav2_params_and_rviz_crash_v8_9.sh \
  preflight_required_scripts_v8_9.sh \
  generate_nav2_runtime_params_v8_9.py \
  validate_nav2_params_v8_9.py \
  start_rviz_resilient_v8_9.sh \
  start_nav2_background_v8_9.sh \
  check_nav2_lifecycle_v8_9.py \
  diagnose_nav2_bringup_v8_9.sh \
  check_tf_sanity_v8_9.py \
  send_short_nav2_goal_v8_9.py \
  run_explore_lite_nav2_v8_9.sh \
  export_nav2_params_fix_rviz_recover_manual_explore_v8_9_package.sh \
  emergency_stop_ground_v8_9.sh \
  source_safe_env_setup_v8_5.sh \
  self_safe_preclean_ground_v8_5.sh \
  search_domain_consistent_stable_lock_pose_v8_6.sh \
  evaluate_tb3_domain_consistent_pose_v8_6.py \
  check_process_visible_start_v8_7.sh \
  host_run_helper_fix_continue_slam_nav2_explore_v8_7.sh; do
  [ -r "${ROOT}/scripts/${f}" ] && cp -a "${ROOT}/scripts/${f}" "${STAGE}/scripts/" 2>/dev/null || true
done
cp -a "${ROOT}/launch/." "${STAGE}/launch/" 2>/dev/null || true
cp -a "${ROOT}/config/." "${STAGE}/config/" 2>/dev/null || true
cp -a "${ROOT}/rviz/." "${STAGE}/rviz/" 2>/dev/null || true

included_files_count="$(find "${STAGE}" -type f 2>/dev/null | wc -l | tr -d ' ')"
failure_class="$(grep -h '^failure_class=' "${FINAL_SUMMARY}" 2>/dev/null | tail -1 | cut -d= -f2-)"
[ -n "${failure_class}" ] || failure_class=UNKNOWN
cat >"${STAGE}/package_manifest.md" <<EOF
# Nav2 Params Fix Rviz Recover Manual Explore V8.9 Package Manifest

RUN_DIR=${RUN_DIR}
tar_gz_path=${PKG}
final_summary=${FINAL_SUMMARY}
console=${RUN_DIR}/console_v8_9.log
stage_timeline=${RUN_DIR}/STAGE_TIMELINE_V8_9.md
included_files_count=${included_files_count}
package_created_at=$(date -Is)
failure_class=${failure_class}
EOF
cp "${STAGE}/package_manifest.md" "${RUN_DIR}/package_manifest.md" 2>/dev/null || true
tar -C "$(dirname "${STAGE}")" -czf "${PKG}" "$(basename "${STAGE}")" || true
echo "package=${PKG}"
echo "manifest=${RUN_DIR}/package_manifest.md"
