#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LOG_DIR="${ROOT}/test-log/latest"
PKG="${ROOT}/latest_v8_16_host_terminal_sim_validation_package.tar.gz"

while [ "$#" -gt 0 ]; do
  case "$1" in
    --root) ROOT="$2"; shift 2 ;;
    --log-dir) LOG_DIR="$2"; shift 2 ;;
    *) shift ;;
  esac
done

if [ -L "${LOG_DIR}" ]; then LOG_DIR="$(readlink -f "${LOG_DIR}")"; fi
STAGE="${ROOT}/test-log/debug_package_manifest/v8_16_host_terminal_$(basename "${LOG_DIR}")"
SUMMARY="${LOG_DIR}/V8_16_SIM_VALIDATION_PACKAGE_SUMMARY.md"
mkdir -p "${STAGE}" "${LOG_DIR}/logs" "${ROOT}/test-log/debug_package_manifest"

stable_dir="UNKNOWN"
if [ -s "${LOG_DIR}/stable_run_dir.txt" ]; then stable_dir="$(cat "${LOG_DIR}/stable_run_dir.txt" 2>/dev/null || echo UNKNOWN)"; fi

missing_files=""
for f in \
  "${ROOT}/reports/V8_16_HOST_TERMINAL_SIM_VALIDATION_PLAN.md" \
  "${ROOT}/reports/V8_16_EXECUTION_ENVIRONMENT_DIAGNOSIS.md" \
  "${ROOT}/reports/V8_16_GAZEBO_FAILURE_CLASSIFICATION.md" \
  "${ROOT}/reports/V8_16_SIM_VALIDATION_METRICS.md" \
  "${ROOT}/reports/V8_16_SIM_VALIDATION_VISUAL_EVIDENCE.md" \
  "${ROOT}/reports/V8_16_SIM_VALIDATION_SUMMARY.md" \
  "${LOG_DIR}/V8_16_SIM_VALIDATION_METRICS.json" \
  "${LOG_DIR}/V8_16_SIM_VALIDATION_METRICS.csv" \
  "${ROOT}/scripts/host_run_v8_16_sim_validation.sh" \
  "${ROOT}/scripts/run_v8_16_host_terminal_sim_validation.sh" \
  "${ROOT}/scripts/diagnose_v8_16_execution_environment.sh" \
  "${ROOT}/scripts/classify_v8_16_gazebo_failure.py" \
  "${ROOT}/scripts/collect_v8_16_sim_metrics.py" \
  "${ROOT}/scripts/capture_v8_16_visual_evidence.sh" \
  "${ROOT}/scripts/export_v8_16_sim_validation_package.sh"; do
  [ -e "${f}" ] || missing_files="${missing_files}${f};"
done

metrics_status="FAIL"
if [ -s "${LOG_DIR}/V8_16_SIM_VALIDATION_METRICS.json" ]; then
  metrics_status="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("validation_result","FAIL"))' "${LOG_DIR}/V8_16_SIM_VALIDATION_METRICS.json" 2>/dev/null || echo FAIL)"
fi

write_package_summary() {
  local created="$1" status="$2"
  local reports_collected screenshots_collected
  reports_collected="$(find "${ROOT}/reports" -maxdepth 1 -type f \( -name 'V8_16_*.md' -o -name 'V8_15_*.md' \) 2>/dev/null | wc -l | tr -d ' ')"
  screenshots_collected="$(find "${LOG_DIR}/visual_evidence" -maxdepth 1 -type f -name 'screenshot_*.png' 2>/dev/null | wc -l | tr -d ' ')"
  cat >"${SUMMARY}" <<EOF
# V8.16 Host Terminal Simulation Validation Package Summary

generated_at=$(date -Is)
package_created=${created}
package_path=${PKG}
reports_collected=${reports_collected}
screenshots_collected=${screenshots_collected}
missing_files=${missing_files:-NONE}
stable_run_dir=${stable_dir}
final_status=${status}
EOF
}

stage_files() {
  rm -rf "${STAGE}"
  mkdir -p "${STAGE}/reports" "${STAGE}/test-log/latest" "${STAGE}/scripts" "${STAGE}/stable_entrypoint" "${STAGE}/previous_v8_15"
  for f in \
    V8_16_HOST_TERMINAL_SIM_VALIDATION_PLAN.md \
    V8_16_EXECUTION_ENVIRONMENT_DIAGNOSIS.md \
    V8_16_GAZEBO_FAILURE_CLASSIFICATION.md \
    V8_16_SIM_VALIDATION_METRICS.md \
    V8_16_SIM_VALIDATION_VISUAL_EVIDENCE.md \
    V8_16_SIM_VALIDATION_SUMMARY.md \
    V8_15_SIM_VALIDATION_SUMMARY.md \
    V8_15_SIM_VALIDATION_METRICS.md \
    V8_15_SIM_VALIDATION_VISUAL_EVIDENCE.md; do
    [ -r "${ROOT}/reports/${f}" ] && cp -a "${ROOT}/reports/${f}" "${STAGE}/reports/" 2>/dev/null || true
  done
  cp -a "${LOG_DIR}/." "${STAGE}/test-log/latest/" 2>/dev/null || true
  if [ -d "${stable_dir}" ]; then
    mkdir -p "${STAGE}/stable_entrypoint/run"
    cp -a "${stable_dir}/." "${STAGE}/stable_entrypoint/run/" 2>/dev/null || true
  fi
  for f in \
    host_run_v8_16_sim_validation.sh \
    run_v8_16_host_terminal_sim_validation.sh \
    diagnose_v8_16_execution_environment.sh \
    classify_v8_16_gazebo_failure.py \
    collect_v8_16_sim_metrics.py \
    capture_v8_16_visual_evidence.sh \
    export_v8_16_sim_validation_package.sh \
    host_run_persistent_interactive_rviz_return_home_v8_14.sh \
    host_run_persistent_interactive_rviz_return_home_v8_14_1.sh \
    emergency_stop_ground_v8_14.sh \
    emergency_stop_ground_v8_14_1.sh; do
    [ -r "${ROOT}/scripts/${f}" ] && cp -a "${ROOT}/scripts/${f}" "${STAGE}/scripts/" 2>/dev/null || true
  done
  if [ -d "${stable_dir}" ]; then
    find "${stable_dir}" -maxdepth 3 -type f \( \
      -name '*FINAL_SUMMARY.md' -o -name '*watchdog*' -o -name '*return_home*' -o \
      -name '*rviz*' -o -name '*nav2*' -o -name '*slam*' -o -name '*gazebo*' -o \
      -name '*gzserver*' -o -name '*gzclient*' -o -name '*robust_gate*' \) -exec cp -a {} "${STAGE}/stable_entrypoint/" \; 2>/dev/null || true
  fi
  latest_v8_15="$(find "${ROOT}/test-log" -maxdepth 1 -type d -name 'v8_15_sim_validation_*' | sort | tail -1)"
  if [ -n "${latest_v8_15}" ] && [ -d "${latest_v8_15}" ]; then
    find "${latest_v8_15}" -maxdepth 4 -type f \( \
      -name '*SUMMARY.md' -o -name '*METRICS*' -o -name '*VISUAL_EVIDENCE*' -o \
      -name '*console.log' -o -name '*gzserver*' -o -name '*gzclient*' -o -name '*gazebo*' \) -exec cp -a {} "${STAGE}/previous_v8_15/" \; 2>/dev/null || true
  fi
  find "${STAGE}" -type d \( -name build -o -name install -o -name log \) -prune -exec rm -rf {} + 2>/dev/null || true
  find "${STAGE}" -type f \( -name '*.bag' -o -name '*.db3' -o -name '*.mcap' -o -name '*.tar.gz' \) -delete 2>/dev/null || true
}

write_package_summary "NO" "${metrics_status}"
stage_files
if tar -C "${STAGE}" -czf "${PKG}" . 2>"${LOG_DIR}/logs/export_v8_16_package_tar.log"; then
  write_package_summary "YES" "${metrics_status}"
  python3 "${ROOT}/scripts/collect_v8_16_sim_metrics.py" --root "${ROOT}" --log-dir "${LOG_DIR}" >/dev/null 2>&1 || true
  stage_files
  tar -C "${STAGE}" -czf "${PKG}" . >>"${LOG_DIR}/logs/export_v8_16_package_tar.log" 2>&1 || true
else
  write_package_summary "NO" "FAIL"
fi

cp -a "${SUMMARY}" "${STAGE}/test-log/latest/" 2>/dev/null || true
exit 0

