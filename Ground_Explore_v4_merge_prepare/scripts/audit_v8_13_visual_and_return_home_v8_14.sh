#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LATEST="${ROOT}/test-log/latest"
SUMMARY="${LATEST}/QUARANTINE_FIX_V89_BACKBONE_EXPLORE_RETURN_HOME_V8_13_FINAL_SUMMARY.md"
RVIZ_MD="${LATEST}/rviz_lightweight_v8_13.md"
RVIZ_ENV="${LATEST}/rviz_process_v8_13.env"
RVIZ_CFG="${LATEST}/ground_explore_v8_13_lightweight.rviz"
EXPLORE_MD="${LATEST}/explore_execution_watchdog_v8_13.md"
CONSOLE="${LATEST}/console_v8_13.log"
REPORT="${ROOT}/reports/V8_14_AUDIT_V8_13_VISUAL_AND_RETURN_HOME.md"
mkdir -p "${ROOT}/reports"

getv() {
  local f="$1" k="$2" d="${3:-UNKNOWN}" v
  v="$(grep -h "^${k}=" "${f}" 2>/dev/null | tail -1 | cut -d= -f2- || true)"
  [ -n "${v}" ] && echo "${v}" || echo "${d}"
}
ge_float() { awk -v a="${1:-0}" -v b="${2:-0}" 'BEGIN{exit !(a+0>=b+0)}'; }

gazebo_pass="$( [ "$(getv "${SUMMARY}" gazebo_started_once NO)" = YES ] && echo YES || echo NO )"
stable_lock_pass="$( [ "$(getv "${SUMMARY}" stable_lock FAIL)" = PASS ] && echo YES || echo NO )"
v8_13_rviz_started="$(getv "${SUMMARY}" rviz_started "$(getv "${RVIZ_ENV}" rviz_started NO)")"
v8_13_rviz_mode="$(getv "${SUMMARY}" rviz_mode "$(getv "${RVIZ_ENV}" rviz_mode UNKNOWN)")"
v8_13_explore_result="$(getv "${SUMMARY}" explore_execution_result "$(getv "${EXPLORE_MD}" explore_execution_result UNKNOWN)")"
v8_13_explore_pass="$( [ "${v8_13_explore_result}" = PASS ] && echo YES || echo NO )"
v8_13_explore_distance="$(getv "${SUMMARY}" explore_odom_distance_m "$(getv "${EXPLORE_MD}" explore_odom_distance_m 0)")"
rviz_interactive_view_missing=YES
rviz_keepalive_missing=YES
rviz_closed_before_user_done=UNKNOWN
return_home_attempted="$(getv "${SUMMARY}" return_home_attempted NO)"
return_home_result="$(getv "${SUMMARY}" return_home_result SKIP)"
return_home_skipped="$( [ "${return_home_result}" = SKIP ] && echo YES || echo NO )"
final_status="$(getv "${SUMMARY}" final_status UNKNOWN)"
failure_class="$(getv "${SUMMARY}" failure_class UNKNOWN)"

grep -Eiq 'Class: rviz_default_plugins/Orbit|MoveCamera|Views:' "${RVIZ_CFG}" 2>/dev/null && rviz_interactive_view_missing=NO
[ -r "${LATEST}/rviz_keepalive_v8_13.md" ] && rviz_keepalive_missing=NO
grep -Eiq 'rviz.*(closed|died|exit|segmentation|killed)' "${CONSOLE}" "${RVIZ_MD}" 2>/dev/null && rviz_closed_before_user_done=YES

cat >"${REPORT}" <<EOF
# V8.14 Audit: V8.13 Visual And Return Home

generated_at=$(date -Is)

V8_14_AUDIT_V8_13_VISUAL_AND_RETURN_HOME_SUMMARY
root=${ROOT}
v8_13_gazebo_pass=${gazebo_pass}
v8_13_stable_lock_pass=${stable_lock_pass}
v8_13_explore_pass=${v8_13_explore_pass}
v8_13_explore_distance=${v8_13_explore_distance}
v8_13_rviz_started=${v8_13_rviz_started}
v8_13_rviz_mode=${v8_13_rviz_mode}
rviz_interactive_view_missing=${rviz_interactive_view_missing}
rviz_keepalive_missing=${rviz_keepalive_missing}
rviz_closed_before_user_done=${rviz_closed_before_user_done}
return_home_attempted=${return_home_attempted}
return_home_skipped=${return_home_skipped}
v8_13_final_status=${final_status}
v8_13_failure_class=${failure_class}
v8_14_required=YES
EOF
cat "${REPORT}"
