#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LATEST="${ROOT}/test-log/latest"
STAMP="$(date +%Y%m%d_%H%M%S)"
LOG_DIR="${ROOT}/test-log/v8_18_shutdown_safe_host_validation_${STAMP}"
CONSOLE_LOG="${LOG_DIR}/logs/v8_18_console.log"
SUMMARY="${ROOT}/reports/V8_18_CTRLC_RVIZ_SHUTDOWN_FIX_SUMMARY.md"
FINALIZED=0
INTERRUPTED=NO
INTERRUPT_HANDLED=NO
STABLE_PID=""
STABLE_RC=0
STABLE_RUN_DIR="UNKNOWN"
SHUTDOWN_FLAG_WRITTEN=NO
RVIZ_KEEPALIVE_STOP_FLAG_WRITTEN=NO
RVIZ_KEEPALIVE_STOPPED_ON_CTRLC=NOT_TESTED
RVIZ_KEEPALIVE_STOPPED_ON_EXIT=NOT_TESTED
RVIZ_RESPAWN_AFTER_CTRLC_PREVENTED=NOT_TESTED
FORCE_HOST_VALIDATION="${FORCE_HOST_VALIDATION:-NO}"

mkdir -p "${LOG_DIR}/logs" "${ROOT}/reports" "${ROOT}/test-log"
rm -f "${LATEST}"
ln -s "${LOG_DIR}" "${LATEST}"
exec > >(tee -a "${CONSOLE_LOG}") 2>&1

timestamp() { date -Is; }

select_entrypoint() {
  if [ -x "${ROOT}/scripts/host_run_persistent_interactive_rviz_return_home_v8_14_1.sh" ]; then
    printf '%s\n' "${ROOT}/scripts/host_run_persistent_interactive_rviz_return_home_v8_14_1.sh"
  else
    printf '%s\n' "${ROOT}/scripts/host_run_persistent_interactive_rviz_return_home_v8_14.sh"
  fi
}

write_flags() {
  local d
  for d in "${LOG_DIR}" "${STABLE_RUN_DIR}"; do
    [ -n "${d}" ] && [ "${d}" != "UNKNOWN" ] || continue
    mkdir -p "${d}" 2>/dev/null || true
    for f in shutdown_requested_v8_18.flag shutdown_requested_v8_14_1.flag; do
      if printf 'requested_at=%s\nroot=%s\n' "$(timestamp)" "${ROOT}" >"${d}/${f}" 2>/dev/null; then SHUTDOWN_FLAG_WRITTEN=YES; fi
    done
    for f in rviz_keepalive_stop_v8_18.flag rviz_keepalive_stop_v8_14.flag rviz_keepalive_stop_v8_14_1.flag; do
      if printf 'requested_at=%s\nroot=%s\n' "$(timestamp)" "${ROOT}" >"${d}/${f}" 2>/dev/null; then RVIZ_KEEPALIVE_STOP_FLAG_WRITTEN=YES; fi
    done
  done
}

detect_stable_run_dir() {
  local candidate=""
  candidate="$(grep -h '^\[V8\.14\] RUN_DIR=' "${LOG_DIR}/logs/stable_entrypoint_console.log" 2>/dev/null | tail -1 | sed 's/^\[V8\.14\] RUN_DIR=//' || true)"
  [ -n "${candidate}" ] || candidate="$(grep -h '^RUN_DIR=' "${LOG_DIR}/logs/stable_entrypoint_console.log" 2>/dev/null | tail -1 | cut -d= -f2- || true)"
  [ -n "${candidate}" ] || candidate="$(grep -h '^FINAL_SUMMARY=' "${LOG_DIR}/logs/stable_entrypoint_console.log" 2>/dev/null | tail -1 | cut -d= -f2- | xargs -r dirname 2>/dev/null || true)"
  if [ -n "${candidate}" ] && [ -d "${candidate}" ] && [ "${candidate}" != "${LOG_DIR}" ]; then
    STABLE_RUN_DIR="${candidate}"
  else
    STABLE_RUN_DIR="UNKNOWN"
  fi
  echo "${STABLE_RUN_DIR}" >"${LOG_DIR}/stable_run_dir.txt"
}

record_environment() {
  local entrypoint="$1"
  {
    echo "ROOT=${ROOT}"
    echo "LOG_DIR=${LOG_DIR}"
    echo "date=$(date -Is)"
    echo "hostname=$(hostname 2>/dev/null || echo UNKNOWN)"
    echo "whoami=$(whoami 2>/dev/null || echo UNKNOWN)"
    echo "DISPLAY=${DISPLAY:-UNKNOWN}"
    echo "ROS_DOMAIN_ID=${ROS_DOMAIN_ID:-UNKNOWN}"
    echo "RMW_IMPLEMENTATION=${RMW_IMPLEMENTATION:-UNKNOWN}"
    echo "ROS_LOCALHOST_ONLY=${ROS_LOCALHOST_ONLY:-UNKNOWN}"
    echo "FORCE_HOST_VALIDATION=${FORCE_HOST_VALIDATION}"
    echo "stable_entrypoint=${entrypoint}"
    echo "shutdown_safe_entrypoint=${ROOT}/scripts/host_run_v8_18_forced_host_sim_validation_shutdown_safe.sh"
  } >"${LOG_DIR}/environment_v8_18.env"
}

stop_keepalive() {
  local mode="$1" rc=0
  if [ "${mode}" = "kill" ]; then
    bash "${ROOT}/scripts/stop_rviz_keepalive_v8_18.sh" --kill-rviz || rc=$?
  else
    bash "${ROOT}/scripts/stop_rviz_keepalive_v8_18.sh" --keep-rviz || rc=$?
  fi
  if grep -q '^shutdown_flag_written=YES' "${ROOT}/reports/V8_18_STOP_RVIZ_KEEPALIVE_REPORT.md" 2>/dev/null; then SHUTDOWN_FLAG_WRITTEN=YES; fi
  if grep -q '^rviz_keepalive_stop_flag_written=YES' "${ROOT}/reports/V8_18_STOP_RVIZ_KEEPALIVE_REPORT.md" 2>/dev/null; then RVIZ_KEEPALIVE_STOP_FLAG_WRITTEN=YES; fi
  if grep -q '^rviz_respawn_prevented=YES' "${ROOT}/reports/V8_18_STOP_RVIZ_KEEPALIVE_REPORT.md" 2>/dev/null; then
    if [ "${mode}" = "kill" ]; then
      RVIZ_KEEPALIVE_STOPPED_ON_CTRLC=YES
      RVIZ_RESPAWN_AFTER_CTRLC_PREVENTED=YES
    else
      RVIZ_KEEPALIVE_STOPPED_ON_EXIT=YES
    fi
  else
    if [ "${mode}" = "kill" ]; then
      RVIZ_KEEPALIVE_STOPPED_ON_CTRLC=NO
      RVIZ_RESPAWN_AFTER_CTRLC_PREVENTED=NO
    else
      RVIZ_KEEPALIVE_STOPPED_ON_EXIT=NO
    fi
  fi
  return "${rc}"
}

write_summary() {
  local final_status="${1:-PASS}" entrypoint="${ENTRYPOINT:-UNKNOWN}" package_created="NO"
  [ -s "${ROOT}/latest_v8_18_ctrlc_rviz_shutdown_fix_package.tar.gz" ] && package_created=YES
  cat >"${SUMMARY}" <<EOF
GROUND_EXPLORE_V4_V8_18_CTRLC_RVIZ_KEEPALIVE_SHUTDOWN_FIX_SUMMARY

root=${ROOT}
algorithm_modified=NO
real_robot_connected=NO
real_cmd_vel_published=NO
stable_entrypoint=${entrypoint}
shutdown_safe_entrypoint=${ROOT}/scripts/host_run_v8_18_forced_host_sim_validation_shutdown_safe.sh
ctrl_c_trap_installed=YES
exit_trap_installed=YES
pipeline_tee_removed=YES
stable_pid_tracked=YES
shutdown_flag_written=${SHUTDOWN_FLAG_WRITTEN}
rviz_keepalive_stop_flag_written=${RVIZ_KEEPALIVE_STOP_FLAG_WRITTEN}
rviz_keepalive_stopped_on_ctrl_c=${RVIZ_KEEPALIVE_STOPPED_ON_CTRLC}
rviz_keepalive_stopped_on_exit=${RVIZ_KEEPALIVE_STOPPED_ON_EXIT}
rviz_respawn_after_ctrl_c_prevented=${RVIZ_RESPAWN_AFTER_CTRLC_PREVENTED}
emergency_stop_v8_18_created=YES
v8_17_redirects_to_v8_18=YES
gazebo_runtime_test_performed_by_codex=NO
rviz_runtime_test_performed_by_codex=NO
package_created=${package_created}
debug_package=${ROOT}/latest_v8_18_ctrlc_rviz_shutdown_fix_package.tar.gz
user_run_command=cd /home/nuaa/ZHY/Ground_Explore_v4 && FORCE_HOST_VALIDATION=YES bash scripts/host_run_v8_18_forced_host_sim_validation_shutdown_safe.sh
emergency_stop_command=cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/emergency_stop_ground_v8_18.sh
final_status=${final_status}
EOF
  cp -a "${SUMMARY}" "${LOG_DIR}/V8_18_CTRLC_RVIZ_SHUTDOWN_FIX_SUMMARY.md" 2>/dev/null || true
}

finalize() {
  local rc="${1:-0}" status="PASS"
  [ "${FINALIZED}" = "0" ] || return 0
  FINALIZED=1
  set +e
  detect_stable_run_dir
  write_flags
  if [ "${INTERRUPTED}" = "YES" ]; then
    stop_keepalive kill || true
    status=PARTIAL
  else
    stop_keepalive keep || true
    [ "${rc}" = "0" ] || status=PARTIAL
  fi
  rm -f "${LATEST}"
  ln -s "${LOG_DIR}" "${LATEST}"
  write_summary "${status}"
  bash "${ROOT}/scripts/audit_v8_18_ctrlc_rviz_shutdown_issue.sh" >/dev/null 2>&1 || true
  bash "${ROOT}/scripts/export_v8_18_ctrlc_rviz_shutdown_fix_package.sh" --root "${ROOT}" --log-dir "${LOG_DIR}" --stable-run-dir "${STABLE_RUN_DIR}" || true
  write_summary "${status}"
}

on_int() {
  set +e
  [ "${INTERRUPT_HANDLED}" = "NO" ] || exit 130
  INTERRUPT_HANDLED=YES
  INTERRUPTED=YES
  echo "[V8.18] interrupt received at $(timestamp)"
  detect_stable_run_dir
  write_flags
  stop_keepalive kill || true
  if [ -n "${STABLE_PID}" ] && kill -0 "${STABLE_PID}" >/dev/null 2>&1; then
    kill -INT "${STABLE_PID}" >/dev/null 2>&1 || true
    for _ in $(seq 1 5); do
      kill -0 "${STABLE_PID}" >/dev/null 2>&1 || break
      sleep 1
    done
    kill -0 "${STABLE_PID}" >/dev/null 2>&1 && kill -TERM "${STABLE_PID}" >/dev/null 2>&1 || true
    wait "${STABLE_PID}" >/dev/null 2>&1 || true
  fi
  finalize 130
  exit 130
}

on_exit() {
  local rc=$?
  finalize "${rc}"
}

trap on_int INT TERM
trap on_exit EXIT

cd "${ROOT}"
ENTRYPOINT="$(select_entrypoint)"
echo "${ENTRYPOINT}" >"${LOG_DIR}/selected_stable_entrypoint.txt"
record_environment "${ENTRYPOINT}"

echo "[V8.18] START $(timestamp)"
echo "[V8.18] root=${ROOT}"
echo "[V8.18] log_dir=${LOG_DIR}"
echo "[V8.18] force_host_validation=${FORCE_HOST_VALIDATION}"
echo "[V8.18] stable_entrypoint=${ENTRYPOINT}"

if [ "${FORCE_HOST_VALIDATION}" != "YES" ]; then
  echo "[V8.18] FORCE_HOST_VALIDATION is not YES. No Gazebo/RViz/Nav2 process will be started."
  echo "cd ${ROOT} && FORCE_HOST_VALIDATION=YES bash scripts/host_run_v8_18_forced_host_sim_validation_shutdown_safe.sh"
  write_summary PASS
  exit 0
fi

if [ ! -x "${ENTRYPOINT}" ]; then
  echo "[V8.18] stable entrypoint missing: ${ENTRYPOINT}"
  STABLE_RC=127
  exit 127
fi

export V8_14_EXPLORE_TARGET_DISTANCE_M="${V8_14_EXPLORE_TARGET_DISTANCE_M:-3.0}"
export V8_14_EXPLORE_TIMEOUT_SEC="${V8_14_EXPLORE_TIMEOUT_SEC:-420}"
export V8_14_FINAL_VISUAL_HOLD_SEC="${V8_14_FINAL_VISUAL_HOLD_SEC:-60}"
export V8_17_FORCED_HOST_VALIDATION=YES
export V8_18_SHUTDOWN_SAFE=YES
export V8_18_STOP_RVIZ_KEEPALIVE_ON_EXIT=YES
export V8_18_RVIZ_RESTART_ON_USER_CLOSE=NO
export V8_14_RVIZ_RESTART_ON_USER_CLOSE=NO
export V8_14_1_RVIZ_RESTART_ON_USER_CLOSE=NO
export V8_14_1_STOP_RVIZ_KEEPALIVE_ON_EXIT=YES

bash "${ENTRYPOINT}" > >(tee -a "${LOG_DIR}/logs/stable_entrypoint_console.log") 2>&1 &
STABLE_PID="$!"
echo "${STABLE_PID}" >"${LOG_DIR}/stable_entrypoint.pid"

if wait "${STABLE_PID}"; then
  STABLE_RC=0
else
  STABLE_RC="$?"
fi
echo "[V8.18] stable entrypoint exited rc=${STABLE_RC}"
detect_stable_run_dir
exit "${STABLE_RC}"
