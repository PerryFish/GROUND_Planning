#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LATEST="${ROOT}/test-log/latest"
RUN_DIR="${1:-${GROUND_EXPLORE_RUN_DIR:-${LATEST}}}"
if [ -L "${RUN_DIR}" ]; then RUN_DIR="$(readlink -f "${RUN_DIR}")"; fi
[ -d "${RUN_DIR}" ] || mkdir -p "${RUN_DIR}"
PKG="${ROOT}/latest_source_safe_visual_nav2_explore_v8_5_package.tar.gz"
FINAL_SUMMARY="${RUN_DIR}/SOURCE_SAFE_VISUAL_NAV2_EXPLORE_V8_5_FINAL_SUMMARY.md"
STAGE="${ROOT}/test-log/debug_package_manifest/source_safe_visual_nav2_explore_v8_5_$(basename "${RUN_DIR}")"

mkdir -p "${RUN_DIR}/logs"
git -C "${ROOT}" status --short >"${RUN_DIR}/git_status_v8_5.txt" 2>&1 || true
git -C "${ROOT}" diff >"${RUN_DIR}/git_diff_v8_5.patch" 2>&1 || true

if [ ! -s "${FINAL_SUMMARY}" ]; then
  cat >"${FINAL_SUMMARY}" <<EOF
# Source Safe Visual Nav2 Explore V8.5 Final Summary

generated_at=$(date -Is)
run_dir=${RUN_DIR}

GROUND_EXPLORE_V4_V8_5_SOURCE_SAFE_VISUAL_NAV2_EXPLORE_SUMMARY
root=${ROOT}
log_dir=${RUN_DIR}
debug_package=${PKG}
run_started=YES
silent_exit_prevented=YES
self_safe_preclean=UNKNOWN
preclean_killed_self=NO
main_pid_survived_preclean=UNKNOWN
env_audit_done=UNKNOWN
direct_parent_source_used=NO
source_safe_env_setup=UNKNOWN
env_probe_status=UNKNOWN
post_preclean_guard_before_env=UNKNOWN
post_preclean_guard_after_env=UNKNOWN
post_preclean_guard_before_gazebo=UNKNOWN
early_exit_after_preclean=UNKNOWN
failed_line=UNKNOWN
failed_rc=UNKNOWN
last_stage=UNKNOWN
final_status=FAIL
failure_class=FINAL_SUMMARY_RECOVERED_BY_EXPORT
user_next_file=${FINAL_SUMMARY}
fallback_upload=${PKG}
EOF
fi

rm -rf "${STAGE}"
mkdir -p "${STAGE}/run" "${STAGE}/reports" "${STAGE}/scripts" "${STAGE}/launch" "${STAGE}/config" "${STAGE}/rviz" "${STAGE}/summaries"
cp -a "${RUN_DIR}/." "${STAGE}/run/" 2>/dev/null || true
cp -a "${ROOT}/reports/." "${STAGE}/reports/" 2>/dev/null || true
for f in \
  host_run_source_safe_visual_nav2_explore_v8_5.sh \
  host_run_visual_planning_explore_v8_5.sh \
  audit_env_source_early_exit_v8_5.sh \
  source_safe_env_setup_v8_5.sh \
  self_safe_preclean_ground_v8_5.sh \
  emergency_stop_ground_v8_5.sh \
  check_process_visible_start_v8_5.sh \
  check_tf_sanity_v8_5.py \
  send_short_nav2_goal_v8_5.py \
  run_explore_lite_nav2_v8_5.sh \
  export_source_safe_visual_nav2_explore_v8_5_package.sh \
  host_run_self_safe_preclean_visual_nav2_explore_v8_4.sh \
  self_safe_preclean_ground_v8_4.sh \
  emergency_stop_ground_v8_4.sh \
  check_tf_sanity_v8_4.py \
  send_short_nav2_goal_v8_4.py \
  run_explore_lite_nav2_v8_4.sh \
  host_run_no_silent_exit_visual_nav2_explore_v8_3.sh \
  emergency_stop_ground_v8_3.sh \
  check_tf_sanity_v8_3.py \
  send_short_nav2_goal_v8_3.py \
  run_explore_lite_nav2_v8_3.sh \
  search_stable_lock_pose_v8_1.sh \
  evaluate_tb3_stable_lock_pose_v8_1.py; do
  [ -r "${ROOT}/scripts/${f}" ] && cp -a "${ROOT}/scripts/${f}" "${STAGE}/scripts/" 2>/dev/null || true
done
cp -a "${ROOT}/launch/." "${STAGE}/launch/" 2>/dev/null || true
cp -a "${ROOT}/config/." "${STAGE}/config/" 2>/dev/null || true
cp -a "${ROOT}/rviz/." "${STAGE}/rviz/" 2>/dev/null || true
find "${RUN_DIR}" -type f \( -name '*summary*.md' -o -name '*v8_5*.json' -o -name '*v8_5*.csv' -o -name '*v8_5*.jsonl' -o -name '*v8_1*.json' -o -name '*v8_1*.csv' -o -name '*v8_1*.jsonl' -o -name 'selected_stable_pose_v8_5.env' -o -name 'source_safe_env_v8_5.env' -o -name 'source_safe_env_setup_v8_5.md' -o -name 'source_safe_env_probe_v8_5.log' -o -name 'console_v8_5.log' -o -name 'STAGE_TIMELINE_V8_5.md' \) 2>/dev/null | while read -r f; do
  cp -a "${f}" "${STAGE}/summaries/" 2>/dev/null || true
done
included_files_count="$(find "${STAGE}" -type f 2>/dev/null | wc -l | tr -d ' ')"
failure_class="$(grep -h '^failure_class=' "${FINAL_SUMMARY}" 2>/dev/null | tail -1 | cut -d= -f2-)"
[ -n "${failure_class}" ] || failure_class=UNKNOWN
cat >"${STAGE}/package_manifest.md" <<EOF
# Source Safe Visual Nav2 Explore V8.5 Package Manifest

RUN_DIR=${RUN_DIR}
tar_gz_path=${PKG}
final_summary=${FINAL_SUMMARY}
console=${RUN_DIR}/console_v8_5.log
stage_timeline=${RUN_DIR}/STAGE_TIMELINE_V8_5.md
included_files_count=${included_files_count}
package_created_at=$(date -Is)
failure_class=${failure_class}
EOF
cp "${STAGE}/package_manifest.md" "${RUN_DIR}/package_manifest.md" 2>/dev/null || true
tar -C "$(dirname "${STAGE}")" -czf "${PKG}" "$(basename "${STAGE}")" || true
echo "package=${PKG}"
echo "manifest=${RUN_DIR}/package_manifest.md"
