#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
REPORT="${ROOT}/reports/V8_8_AUDIT_V8_7_NAV2_BLOCKING.md"
MAIN="${ROOT}/scripts/host_run_helper_fix_continue_slam_nav2_explore_v8_7.sh"
LATEST="${ROOT}/test-log/latest"
CONSOLE="${LATEST}/console_v8_7.log"
STAGE_ENV="${LATEST}/stage_status_v8_7.env"
SUMMARY="${LATEST}/HELPER_FIX_CONTINUE_SLAM_NAV2_EXPLORE_V8_7_FINAL_SUMMARY.md"
mkdir -p "${ROOT}/reports"

yesno_file() { [ -e "$1" ] && echo YES || echo NO; }
grep_yesno() {
  local pattern="$1"; shift
  if grep -Eqs "${pattern}" "$@" 2>/dev/null; then echo YES; else echo NO; fi
}

v8_7_main_exists="$(yesno_file "${MAIN}")"
v8_7_entered_start_nav2="$(grep_yesno '\[V8\.7\]\[STAGE_START\] start_nav2|last_stage=start_nav2' "${CONSOLE}" "${STAGE_ENV}")"
v8_7_start_nav2_pass_seen="$(grep_yesno '\[V8\.7\]\[STAGE_PASS\] start_nav2|start_nav2 PASS' "${CONSOLE}" "${LATEST}/STAGE_TIMELINE_V8_7.md")"
v8_7_summary_generated="$(yesno_file "${SUMMARY}")"
v8_7_likely_foreground_nav2_launch=NO
if [ -r "${MAIN}" ]; then
  if awk '
    /start_nav2\(\)/ {inside=1}
    inside && /ros2 launch nav2_bringup navigation_launch.py/ {
      seen=1
      if ($0 !~ /&[[:space:]]*($|#)/) foreground=1
    }
    inside && /^}/ {inside=0}
    END {exit !(seen && foreground)}
  ' "${MAIN}"; then
    v8_7_likely_foreground_nav2_launch=YES
  fi
fi
v8_7_missing_nav2_ready_stage=NO
if [ -r "${MAIN}" ] && ! grep -Eq 'run_stage[[:space:]]+nav2_ready_check|nav2_ready_check\(\)' "${MAIN}"; then
  v8_7_missing_nav2_ready_stage=YES
fi
if [ -r "${MAIN}" ] && grep -Eq 'start_nav2\(\)' "${MAIN}" && awk '
  /start_nav2\(\)/ {inside=1}
  inside && /lifecycle_active|topic_exists \/global_costmap|cmd_vel_connected/ {waits=1}
  inside && /^}/ {inside=0}
  END {exit !waits}
' "${MAIN}"; then
  v8_7_missing_nav2_ready_stage=YES
fi
v8_7_ctrl_c_export_failed=NO
[ "${v8_7_entered_start_nav2}" = "YES" ] && [ "${v8_7_summary_generated}" = "NO" ] && v8_7_ctrl_c_export_failed=YES
v8_7_stable_lock_pass="$(grep_yesno '\[V8\.7\]\[STAGE_PASS\] stable_lock|stable_lock=PASS' "${CONSOLE}" "${SUMMARY}")"
v8_7_slam_map_odom_pass="$(grep_yesno '\[V8\.7\]\[STAGE_PASS\] tf_map_odom|map_odom_ready=PASS|overall_status.: .PASS' "${CONSOLE}" "${SUMMARY}" "${LATEST}/tf_map_odom_sanity_v8_7.json")"
v8_7_rviz_pass="$(grep_yesno '\[V8\.7\]\[STAGE_PASS\] start_rviz|rviz_started=YES|rviz_started=PARTIAL' "${CONSOLE}" "${SUMMARY}")"

cat >"${REPORT}" <<EOF
# V8.8 Audit V8.7 Nav2 Blocking

generated_at=$(date -Is)

V8_8_AUDIT_V8_7_NAV2_BLOCKING_SUMMARY
root=${ROOT}
v8_7_main_exists=${v8_7_main_exists}
v8_7_entered_start_nav2=${v8_7_entered_start_nav2}
v8_7_start_nav2_pass_seen=${v8_7_start_nav2_pass_seen}
v8_7_summary_generated=${v8_7_summary_generated}
v8_7_likely_foreground_nav2_launch=${v8_7_likely_foreground_nav2_launch}
v8_7_missing_nav2_ready_stage=${v8_7_missing_nav2_ready_stage}
v8_7_ctrl_c_export_failed=${v8_7_ctrl_c_export_failed}
v8_7_stable_lock_pass=${v8_7_stable_lock_pass}
v8_7_slam_map_odom_pass=${v8_7_slam_map_odom_pass}
v8_7_rviz_pass=${v8_7_rviz_pass}
v8_8_required=YES
EOF

cat "${REPORT}"
exit 0
