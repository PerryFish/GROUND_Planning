#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LATEST="${ROOT}/test-log/latest"
RUN_DIR="${1:-${GROUND_EXPLORE_RUN_DIR:-${LATEST}}}"
if [ -L "${RUN_DIR}" ]; then RUN_DIR="$(readlink -f "${RUN_DIR}")"; fi
[ -d "${RUN_DIR}" ] || mkdir -p "${RUN_DIR}"
PKG="${ROOT}/latest_explore_watchdog_return_home_v8_10_package.tar.gz"
FINAL_SUMMARY="${RUN_DIR}/EXPLORE_WATCHDOG_RETURN_HOME_V8_10_FINAL_SUMMARY.md"
STAGE="${ROOT}/test-log/debug_package_manifest/explore_watchdog_return_home_v8_10_$(basename "${RUN_DIR}")"
mkdir -p "${RUN_DIR}/logs" "${ROOT}/test-log/debug_package_manifest"

git -C "${ROOT}" status --short >"${RUN_DIR}/git_status_v8_10.txt" 2>&1 || true
git -C "${ROOT}" diff >"${RUN_DIR}/git_diff_v8_10.patch" 2>&1 || true

if [ ! -s "${FINAL_SUMMARY}" ]; then
  cat >"${FINAL_SUMMARY}" <<EOF
# Explore Watchdog Return Home V8.10 Final Summary

generated_at=$(date -Is)
run_dir=${RUN_DIR}

GROUND_EXPLORE_V4_V8_10_EXPLORE_WATCHDOG_RETURN_HOME_SUMMARY
root=${ROOT}
log_dir=${RUN_DIR}
debug_package=${PKG}
run_started=YES
v8_9_audited=UNKNOWN
v8_9_manual_goal_pass=UNKNOWN
nav2_ready=UNKNOWN
manual_goal_test=SKIP
manual_odom_distance_m=0
home_pose_recorded=UNKNOWN
home_x=UNKNOWN
home_y=UNKNOWN
home_yaw=UNKNOWN
explore_lite_started=UNKNOWN
explore_profile_primary=UNKNOWN
explore_profile_switch_count=0
frontier_or_goal_count=0
path_count=0
cmd_vel_nonzero_count=0
explore_odom_distance_m=0
path_without_cmd_vel_events=0
cmd_vel_without_odom_events=0
goal_no_progress_events=0
same_goal_too_long_events=0
costmap_clear_count=0
goal_cancel_count=0
goal_reissue_count=0
fallback_frontier_used=UNKNOWN
fallback_frontier_goal_count=0
fallback_frontier_success=UNKNOWN
explore_execution_result=UNKNOWN
explore_completion_reason=UNKNOWN
return_home_attempted=UNKNOWN
return_home_result=UNKNOWN
return_home_goal_accepted=UNKNOWN
return_home_cmd_vel_seen=UNKNOWN
return_home_odom_distance_m=0
distance_to_home_start=UNKNOWN
distance_to_home_end=UNKNOWN
robot_flip_detected=UNKNOWN
costmap_out_of_bounds_count=UNKNOWN
tf_error_count=UNKNOWN
processes_left_running=YES
emergency_stop_command=cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/emergency_stop_ground_v8_10.sh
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
  host_run_explore_watchdog_return_home_v8_10.sh \
  host_run_visual_planning_explore_v8_10.sh \
  audit_v8_9_explore_execution_v8_10.sh \
  monitor_explore_execution_v8_10.py \
  fallback_frontier_nav2_driver_v8_10.py \
  return_home_nav2_v8_10.py \
  generate_explore_lite_runtime_v8_10.py \
  clear_nav2_costmaps_v8_10.sh \
  check_nav2_execution_health_v8_10.py \
  export_explore_watchdog_return_home_v8_10_package.sh \
  emergency_stop_ground_v8_10.sh \
  generate_nav2_runtime_params_v8_9.py \
  validate_nav2_params_v8_9.py \
  start_nav2_background_v8_9.sh \
  check_nav2_lifecycle_v8_9.py \
  send_short_nav2_goal_v8_9.py \
  start_rviz_resilient_v8_9.sh \
  source_safe_env_setup_v8_5.sh \
  self_safe_preclean_ground_v8_5.sh \
  search_domain_consistent_stable_lock_pose_v8_6.sh \
  evaluate_tb3_domain_consistent_pose_v8_6.py; do
  [ -r "${ROOT}/scripts/${f}" ] && cp -a "${ROOT}/scripts/${f}" "${STAGE}/scripts/" 2>/dev/null || true
done
cp -a "${ROOT}/launch/." "${STAGE}/launch/" 2>/dev/null || true
cp -a "${ROOT}/config/." "${STAGE}/config/" 2>/dev/null || true
cp -a "${ROOT}/rviz/." "${STAGE}/rviz/" 2>/dev/null || true
included_files_count="$(find "${STAGE}" -type f 2>/dev/null | wc -l | tr -d ' ')"
failure_class="$(grep -h '^failure_class=' "${FINAL_SUMMARY}" 2>/dev/null | tail -1 | cut -d= -f2-)"
[ -n "${failure_class}" ] || failure_class=UNKNOWN
cat >"${STAGE}/package_manifest.md" <<EOF
# Explore Watchdog Return Home V8.10 Package Manifest

RUN_DIR=${RUN_DIR}
tar_gz_path=${PKG}
final_summary=${FINAL_SUMMARY}
console=${RUN_DIR}/console_v8_10.log
stage_timeline=${RUN_DIR}/STAGE_TIMELINE_V8_10.md
included_files_count=${included_files_count}
package_created_at=$(date -Is)
failure_class=${failure_class}
EOF
cp "${STAGE}/package_manifest.md" "${RUN_DIR}/package_manifest.md" 2>/dev/null || true
tar -C "$(dirname "${STAGE}")" -czf "${PKG}" "$(basename "${STAGE}")" || true
echo "package=${PKG}"
echo "manifest=${RUN_DIR}/package_manifest.md"
