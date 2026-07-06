#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
REPORT="${ROOT}/reports/V8_7_AUDIT_V8_6_HELPER_MISSING.md"
LATEST="${ROOT}/test-log/latest"
RUN_DIR="${LATEST}"
if [ -L "${RUN_DIR}" ]; then RUN_DIR="$(readlink -f "${RUN_DIR}")"; fi
V86_MAIN="${ROOT}/scripts/host_run_domain_consistent_visual_nav2_explore_v8_6.sh"
V86_HELPER="${ROOT}/scripts/check_process_visible_start_v8_6.sh"
CONSOLE="${RUN_DIR}/console_v8_6.log"
SUMMARY="${RUN_DIR}/DOMAIN_CONSISTENT_VISUAL_NAV2_EXPLORE_V8_6_FINAL_SUMMARY.md"
mkdir -p "${ROOT}/reports"

getv() {
  local f="$1" k="$2" d="${3:-UNKNOWN}" v
  v="$(grep -h "^${k}=" "${f}" 2>/dev/null | tail -1 | cut -d= -f2- || true)"
  [ -n "${v}" ] && echo "${v}" || echo "${d}"
}

v8_6_main_exists=NO
[ -r "${V86_MAIN}" ] && v8_6_main_exists=YES
v8_6_references_check_process_helper=NO
grep -Eq 'check_process_visible_start_v8_6\.sh' "${V86_MAIN}" 2>/dev/null && v8_6_references_check_process_helper=YES
v8_6_check_process_helper_exists=NO
[ -r "${V86_HELPER}" ] && v8_6_check_process_helper_exists=YES
helper_missing_confirmed=NO
if [ "${v8_6_references_check_process_helper}" = "YES" ] && [ "${v8_6_check_process_helper_exists}" = "NO" ]; then helper_missing_confirmed=YES; fi
v8_6_start_gazebo_helper_missing=NO
if [ -r "${CONSOLE}" ] && awk '
  /\[V8\.6\]\[STAGE_START\] start_gazebo/ {in_stage=1}
  /\[V8\.6\]\[STAGE_(PASS|FAIL)\] start_gazebo/ {in_stage=0}
  in_stage && /check_process_visible_start_v8_6\.sh|No such file|没有那个文件/ {found=1}
  END {exit !found}
' "${CONSOLE}"; then v8_6_start_gazebo_helper_missing=YES; fi
v8_6_start_rviz_helper_missing=NO
if [ -r "${CONSOLE}" ] && awk '
  /\[V8\.6\]\[STAGE_START\] start_rviz/ {in_stage=1}
  /\[V8\.6\]\[STAGE_(PASS|FAIL)\] start_rviz/ {in_stage=0}
  in_stage && /check_process_visible_start_v8_6\.sh|No such file|没有那个文件/ {found=1}
  END {exit !found}
' "${CONSOLE}"; then v8_6_start_rviz_helper_missing=YES; fi
v8_6_stable_lock_pass=NO
[ "$(getv "${SUMMARY}" stable_lock FAIL)" = "PASS" ] && v8_6_stable_lock_pass=YES
v8_6_domain_contract_pass=NO
[ "$(getv "${SUMMARY}" domain_contract FAIL)" = "PASS" ] && v8_6_domain_contract_pass=YES
v8_6_rviz_pid_recorded=NO
rviz_pid="$(getv "${SUMMARY}" rviz_pid NONE)"
[ "${rviz_pid}" != "NONE" ] && [ -n "${rviz_pid}" ] && v8_6_rviz_pid_recorded=YES
v8_6_false_rviz_failure=NO
if [ "$(getv "${SUMMARY}" rviz_started NO)" = "YES" ] && [ "$(getv "${SUMMARY}" failure_class UNKNOWN)" = "RVIZ_NOT_STARTED" ]; then v8_6_false_rviz_failure=YES; fi
v8_6_stopped_before_slam=NO
[ "$(getv "${SUMMARY}" slam_started NO)" != "YES" ] && v8_6_stopped_before_slam=YES
v8_6_processes_left_running="$(getv "${SUMMARY}" processes_left_running UNKNOWN)"

cat >"${REPORT}" <<EOF
# V8.7 Audit V8.6 Helper Missing

generated_at=$(date -Is)
root=${ROOT}
latest_run_dir=${RUN_DIR}

V8_7_AUDIT_V8_6_HELPER_MISSING_SUMMARY
root=${ROOT}
v8_6_main_exists=${v8_6_main_exists}
v8_6_references_check_process_helper=${v8_6_references_check_process_helper}
v8_6_check_process_helper_exists=${v8_6_check_process_helper_exists}
helper_missing_confirmed=${helper_missing_confirmed}
v8_6_start_gazebo_helper_missing=${v8_6_start_gazebo_helper_missing}
v8_6_start_rviz_helper_missing=${v8_6_start_rviz_helper_missing}
v8_6_stable_lock_pass=${v8_6_stable_lock_pass}
v8_6_domain_contract_pass=${v8_6_domain_contract_pass}
v8_6_rviz_pid_recorded=${v8_6_rviz_pid_recorded}
v8_6_false_rviz_failure=${v8_6_false_rviz_failure}
v8_6_stopped_before_slam=${v8_6_stopped_before_slam}
v8_6_processes_left_running=${v8_6_processes_left_running}
v8_7_required=YES
EOF
cat "${REPORT}"
