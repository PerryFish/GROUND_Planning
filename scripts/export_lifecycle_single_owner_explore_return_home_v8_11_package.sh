#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LATEST="${ROOT}/test-log/latest"
RUN_DIR="${1:-${GROUND_EXPLORE_RUN_DIR:-${LATEST}}}"
if [ -L "${RUN_DIR}" ]; then RUN_DIR="$(readlink -f "${RUN_DIR}")"; fi
[ -d "${RUN_DIR}" ] || mkdir -p "${RUN_DIR}"
PKG="${ROOT}/latest_lifecycle_single_owner_explore_return_home_v8_11_package.tar.gz"
FINAL_SUMMARY="${RUN_DIR}/LIFECYCLE_SINGLE_OWNER_EXPLORE_RETURN_HOME_V8_11_FINAL_SUMMARY.md"
STAGE="${ROOT}/test-log/debug_package_manifest/lifecycle_single_owner_explore_return_home_v8_11_$(basename "${RUN_DIR}")"
mkdir -p "${RUN_DIR}/logs" "${ROOT}/test-log/debug_package_manifest"
git -C "${ROOT}" status --short >"${RUN_DIR}/git_status_v8_11.txt" 2>&1 || true
git -C "${ROOT}" diff >"${RUN_DIR}/git_diff_v8_11.patch" 2>&1 || true
if [ ! -s "${FINAL_SUMMARY}" ]; then
  cat >"${FINAL_SUMMARY}" <<EOF
# Lifecycle Single Owner Explore Return Home V8.11 Final Summary

generated_at=$(date -Is)
run_dir=${RUN_DIR}

GROUND_EXPLORE_V4_V8_11_LIFECYCLE_SINGLE_OWNER_EXPLORE_RETURN_HOME_SUMMARY
root=${ROOT}
log_dir=${RUN_DIR}
debug_package=${PKG}
run_started=YES
v8_10_lifecycle_conflict_audited=UNKNOWN
single_lifecycle_owner=YES
nav2_lifecycle_owner=UNKNOWN
observe_only_checker=YES
manual_lifecycle_transition_attempted_during_autostart=NO
nav2_ready=UNKNOWN
manual_goal_test=SKIP
explore_execution_result=SKIP
return_home_result=SKIP
processes_left_running=YES
emergency_stop_command=cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/emergency_stop_ground_v8_11.sh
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
  host_run_lifecycle_single_owner_explore_return_home_v8_11.sh \
  host_run_visual_planning_explore_v8_11.sh \
  audit_v8_10_lifecycle_conflict_v8_11.sh \
  start_rviz_lightweight_only_v8_11.sh \
  start_nav2_single_owner_v8_11.sh \
  check_nav2_lifecycle_observe_only_v8_11.py \
  recover_nav2_lifecycle_single_owner_v8_11.sh \
  check_tf_sanity_v8_11.py \
  send_short_nav2_goal_v8_11.py \
  monitor_explore_execution_v8_11.py \
  fallback_frontier_nav2_driver_v8_11.py \
  return_home_nav2_v8_11.py \
  run_explore_lite_nav2_v8_11.sh \
  export_lifecycle_single_owner_explore_return_home_v8_11_package.sh \
  emergency_stop_ground_v8_11.sh \
  generate_nav2_runtime_params_v8_9.py \
  validate_nav2_params_v8_9.py \
  generate_explore_lite_runtime_v8_10.py \
  clear_nav2_costmaps_v8_10.sh \
  check_nav2_execution_health_v8_10.py \
  search_domain_consistent_stable_lock_pose_v8_6.sh \
  evaluate_tb3_domain_consistent_pose_v8_6.py \
  source_safe_env_setup_v8_5.sh \
  self_safe_preclean_ground_v8_5.sh; do
  [ -r "${ROOT}/scripts/${f}" ] && cp -a "${ROOT}/scripts/${f}" "${STAGE}/scripts/" 2>/dev/null || true
done
cp -a "${ROOT}/launch/." "${STAGE}/launch/" 2>/dev/null || true
cp -a "${ROOT}/config/." "${STAGE}/config/" 2>/dev/null || true
cp -a "${ROOT}/rviz/." "${STAGE}/rviz/" 2>/dev/null || true
included_files_count="$(find "${STAGE}" -type f 2>/dev/null | wc -l | tr -d ' ')"
cat >"${STAGE}/package_manifest.md" <<EOF
# Lifecycle Single Owner Explore Return Home V8.11 Package Manifest

RUN_DIR=${RUN_DIR}
tar_gz_path=${PKG}
final_summary=${FINAL_SUMMARY}
console=${RUN_DIR}/console_v8_11.log
stage_timeline=${RUN_DIR}/STAGE_TIMELINE_V8_11.md
included_files_count=${included_files_count}
package_created_at=$(date -Is)
EOF
cp "${STAGE}/package_manifest.md" "${RUN_DIR}/package_manifest.md" 2>/dev/null || true
tar -C "$(dirname "${STAGE}")" -czf "${PKG}" "$(basename "${STAGE}")" || true
echo "package=${PKG}"
echo "manifest=${RUN_DIR}/package_manifest.md"
