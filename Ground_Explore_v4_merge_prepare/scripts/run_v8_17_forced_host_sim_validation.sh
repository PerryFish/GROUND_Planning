#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LATEST="${ROOT}/test-log/latest"
STAMP="$(date +%Y%m%d_%H%M%S)"
LOG_DIR="${ROOT}/test-log/v8_17_forced_host_sim_validation_${STAMP}"
CONSOLE_LOG="${LOG_DIR}/logs/v8_17_console.log"
FINALIZED=0
INTERRUPTED=NO
STABLE_RC=0
STABLE_PID=""
STABLE_RUN_DIR="UNKNOWN"
SKIPPED_STABLE_RUN=NO
FORCE_HOST_VALIDATION="${FORCE_HOST_VALIDATION:-NO}"

mkdir -p "${LOG_DIR}/logs" "${LOG_DIR}/visual_evidence" "${ROOT}/reports"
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

detect_stable_run_dir() {
  local candidate=""
  candidate="$(grep -h '^run_dir=' "${LOG_DIR}/logs/stable_entrypoint_console.log" 2>/dev/null | tail -1 | cut -d= -f2- || true)"
  if [ -z "${candidate}" ]; then
    candidate="$(grep -h '^FINAL_SUMMARY=' "${LOG_DIR}/logs/stable_entrypoint_console.log" 2>/dev/null | tail -1 | cut -d= -f2- | xargs -r dirname 2>/dev/null || true)"
  fi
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
    echo "generated_at=$(timestamp)"
    echo "ROOT=${ROOT}"
    echo "LOG_DIR=${LOG_DIR}"
    echo "date=$(date -Is)"
    echo "hostname=$(hostname 2>/dev/null || echo UNKNOWN)"
    echo "whoami=$(whoami 2>/dev/null || echo UNKNOWN)"
    echo "DISPLAY=${DISPLAY:-UNKNOWN}"
    echo "ROS_DISTRO=${ROS_DISTRO:-UNKNOWN}"
    echo "ROS_DOMAIN_ID=${ROS_DOMAIN_ID:-UNKNOWN}"
    echo "RMW_IMPLEMENTATION=${RMW_IMPLEMENTATION:-UNKNOWN}"
    echo "ROS_LOCALHOST_ONLY=${ROS_LOCALHOST_ONLY:-UNKNOWN}"
    echo "FORCE_HOST_VALIDATION=${FORCE_HOST_VALIDATION}"
    echo "selected_stable_entrypoint=${entrypoint}"
    echo "v8_14_1_exists=$([ -e "${ROOT}/scripts/host_run_persistent_interactive_rviz_return_home_v8_14_1.sh" ] && echo YES || echo NO)"
    echo "v8_14_exists=$([ -e "${ROOT}/scripts/host_run_persistent_interactive_rviz_return_home_v8_14.sh" ] && echo YES || echo NO)"
  } >"${LOG_DIR}/environment_v8_17.env"
  git -C "${ROOT}" status --short >"${LOG_DIR}/git_status_v8_17.txt" 2>&1 || true
  git -C "${ROOT}" diff --stat >"${LOG_DIR}/git_diff_stat_v8_17.txt" 2>&1 || true
}

finalize() {
  local rc="${1:-0}"
  [ "${FINALIZED}" = "0" ] || return 0
  FINALIZED=1
  echo "[V8.17] finalize rc=${rc} interrupted=${INTERRUPTED} at $(timestamp)"
  detect_stable_run_dir
  rm -f "${LATEST}"
  ln -s "${LOG_DIR}" "${LATEST}"
  {
    echo "stable_rc=${STABLE_RC}"
    echo "interrupted=${INTERRUPTED}"
    echo "stable_run_dir=${STABLE_RUN_DIR}"
    echo "skipped_stable_run=${SKIPPED_STABLE_RUN}"
    echo "force_host_validation=${FORCE_HOST_VALIDATION}"
    echo "finalize_rc=${rc}"
    echo "finalized_at=$(timestamp)"
  } >"${LOG_DIR}/v8_17_runtime_status.env"
  python3 "${ROOT}/scripts/collect_v8_17_sim_metrics.py" --root "${ROOT}" --log-dir "${LOG_DIR}" || true
  bash "${ROOT}/scripts/capture_v8_17_visual_evidence.sh" --root "${ROOT}" --log-dir "${LOG_DIR}" || true
  bash "${ROOT}/scripts/export_v8_17_forced_host_sim_validation_package.sh" --root "${ROOT}" --log-dir "${LOG_DIR}" || true
  python3 "${ROOT}/scripts/collect_v8_17_sim_metrics.py" --root "${ROOT}" --log-dir "${LOG_DIR}" || true
  rm -f "${LATEST}"
  ln -s "${LOG_DIR}" "${LATEST}"
  echo "[V8.17] summary=${ROOT}/reports/V8_17_SIM_VALIDATION_SUMMARY.md"
  echo "[V8.17] package=${ROOT}/latest_v8_17_forced_host_sim_validation_package.tar.gz"
  echo "[V8.17] upload_to_gpt=${ROOT}/latest_v8_17_forced_host_sim_validation_package.tar.gz"
}

on_int() {
  INTERRUPTED=YES
  echo "[V8.17] interrupt received at $(timestamp)"
  if [ -n "${STABLE_PID}" ] && kill -0 "${STABLE_PID}" >/dev/null 2>&1; then
    kill -INT "${STABLE_PID}" >/dev/null 2>&1 || true
    wait "${STABLE_PID}" || STABLE_RC="$?"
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

echo "[V8.17] START $(timestamp)"
echo "[V8.17] root=${ROOT}"
echo "[V8.17] log_dir=${LOG_DIR}"
echo "[V8.17] force_host_validation=${FORCE_HOST_VALIDATION}"
echo "[V8.17] stable_entrypoint=${ENTRYPOINT}"
echo "[V8.17] This command must be run in a normal Ubuntu graphical terminal."

bash "${ROOT}/scripts/diagnose_v8_17_host_environment_warning_only.sh" --root "${ROOT}" --log-dir "${LOG_DIR}" || {
  if [ "${V8_17_ABORT_ON_ENV_RISK:-NO}" = "YES" ]; then
    SKIPPED_STABLE_RUN=YES
    echo "[V8.17] Environment risk abort requested by V8_17_ABORT_ON_ENV_RISK=YES"
    exit 20
  fi
  true
}

if [ "${FORCE_HOST_VALIDATION}" != "YES" ]; then
  SKIPPED_STABLE_RUN=YES
  echo "[V8.17] FORCE_HOST_VALIDATION is not YES."
  echo "[V8.17] Re-run from a normal Ubuntu graphical terminal with:"
  echo "cd ${ROOT} && FORCE_HOST_VALIDATION=YES bash scripts/host_run_v8_17_forced_host_sim_validation.sh"
  exit 0
fi

if [ "${V8_17_ABORT_ON_ENV_RISK:-NO}" = "YES" ]; then
  risk="$(grep -h '^operation_not_permitted_risk=' "${LOG_DIR}/V8_17_HOST_ENVIRONMENT_WARNING_ONLY.md" 2>/dev/null | tail -1 | cut -d= -f2- || echo NO)"
  if [ "${risk}" = "YES" ]; then
    SKIPPED_STABLE_RUN=YES
    echo "[V8.17] Aborting because V8_17_ABORT_ON_ENV_RISK=YES and operation_not_permitted_risk=YES"
    exit 21
  fi
fi

if [ ! -x "${ENTRYPOINT}" ]; then
  echo "[V8.17] stable entrypoint missing: ${ENTRYPOINT}"
  STABLE_RC=127
  exit 127
fi

export V8_14_EXPLORE_TARGET_DISTANCE_M="${V8_14_EXPLORE_TARGET_DISTANCE_M:-3.0}"
export V8_14_EXPLORE_TIMEOUT_SEC="${V8_14_EXPLORE_TIMEOUT_SEC:-420}"
export V8_14_FINAL_VISUAL_HOLD_SEC="${V8_14_FINAL_VISUAL_HOLD_SEC:-60}"
export V8_17_FORCED_HOST_VALIDATION=YES
export V8_17_CAPTURE_EVIDENCE=YES

(
  cd "${ROOT}"
  bash "${ENTRYPOINT}"
) > >(tee -a "${LOG_DIR}/logs/stable_entrypoint_console.log") 2>&1 &
STABLE_PID="$!"
echo "${STABLE_PID}" >"${LOG_DIR}/stable_entrypoint.pid"

if wait "${STABLE_PID}"; then
  STABLE_RC=0
else
  STABLE_RC="$?"
fi
echo "[V8.17] stable entrypoint exited rc=${STABLE_RC}"
detect_stable_run_dir
exit 0

