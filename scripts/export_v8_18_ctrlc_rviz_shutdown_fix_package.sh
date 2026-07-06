#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LOG_DIR="${ROOT}/test-log/latest"
STABLE_RUN_DIR="${STABLE_RUN_DIR:-UNKNOWN}"
PKG="${ROOT}/latest_v8_18_ctrlc_rviz_shutdown_fix_package.tar.gz"
while [ "$#" -gt 0 ]; do
  case "$1" in
    --root) ROOT="$2"; shift 2 ;;
    --log-dir) LOG_DIR="$2"; shift 2 ;;
    --stable-run-dir) STABLE_RUN_DIR="$2"; shift 2 ;;
    *) shift ;;
  esac
done
if [ -L "${LOG_DIR}" ]; then LOG_DIR="$(readlink -f "${LOG_DIR}")"; fi
if [ "${STABLE_RUN_DIR}" = "UNKNOWN" ] && [ -r "${LOG_DIR}/stable_run_dir.txt" ]; then
  STABLE_RUN_DIR="$(cat "${LOG_DIR}/stable_run_dir.txt" 2>/dev/null || echo UNKNOWN)"
fi

STAGE="${ROOT}/test-log/debug_package_manifest/v8_18_ctrlc_rviz_shutdown_fix_$(basename "${LOG_DIR}" 2>/dev/null || echo latest)"
SUMMARY="${ROOT}/reports/V8_18_CTRLC_RVIZ_SHUTDOWN_FIX_SUMMARY.md"
mkdir -p "${LOG_DIR}/logs" "${STAGE}" "${STAGE}/reports" "${STAGE}/test-log/latest" "${STAGE}/scripts" "${STAGE}/stable_entrypoint" "${ROOT}/reports" "${ROOT}/test-log/debug_package_manifest"
rm -rf "${STAGE}"
mkdir -p "${STAGE}/reports" "${STAGE}/test-log/latest" "${STAGE}/scripts" "${STAGE}/stable_entrypoint/run"

for f in \
  V8_18_CTRLC_RVIZ_SHUTDOWN_FIX_AUDIT.md \
  V8_18_CTRLC_RVIZ_SHUTDOWN_FIX_SUMMARY.md \
  V8_18_STOP_RVIZ_KEEPALIVE_REPORT.md \
  V8_17_SIM_VALIDATION_SUMMARY.md; do
  [ -r "${ROOT}/reports/${f}" ] && cp -a "${ROOT}/reports/${f}" "${STAGE}/reports/" 2>/dev/null || true
done

[ -d "${LOG_DIR}" ] && cp -a "${LOG_DIR}/." "${STAGE}/test-log/latest/" 2>/dev/null || true

if [ -d "${STABLE_RUN_DIR}" ]; then
  cp -a "${STABLE_RUN_DIR}/." "${STAGE}/stable_entrypoint/run/" 2>/dev/null || true
fi

for f in \
  host_run_v8_18_forced_host_sim_validation_shutdown_safe.sh \
  run_v8_18_shutdown_safe_host_validation.sh \
  stop_rviz_keepalive_v8_18.sh \
  emergency_stop_ground_v8_18.sh \
  export_v8_18_ctrlc_rviz_shutdown_fix_package.sh \
  audit_v8_18_ctrlc_rviz_shutdown_issue.sh \
  host_run_v8_17_forced_host_sim_validation.sh \
  run_v8_17_forced_host_sim_validation.sh \
  host_run_persistent_interactive_rviz_return_home_v8_14.sh \
  host_run_persistent_interactive_rviz_return_home_v8_14_1.sh \
  monitor_rviz_keepalive_v8_14.sh \
  emergency_stop_ground_v8_14.sh; do
  [ -r "${ROOT}/scripts/${f}" ] && cp -a "${ROOT}/scripts/${f}" "${STAGE}/scripts/" 2>/dev/null || true
done

if [ -d "${LOG_DIR}/logs" ]; then
  find "${LOG_DIR}/logs" -maxdepth 1 -type f \( \
    -name '*stable_entrypoint_console.log' -o -name '*rviz*' -o -name '*gazebo*' -o -name '*gzserver*' -o -name '*gzclient*' -o \
    -name '*nav2*' -o -name '*slam*' -o -name '*explore*' \) -exec cp -a {} "${STAGE}/test-log/latest/" \; 2>/dev/null || true
fi
if [ -d "${STABLE_RUN_DIR}" ]; then
  find "${STABLE_RUN_DIR}" -maxdepth 4 -type f \( \
    -name '*summary*.md' -o -name '*SUMMARY*.md' -o -name '*rviz*' -o -name '*gazebo*' -o -name '*gzserver*' -o -name '*gzclient*' -o \
    -name '*nav2*' -o -name '*slam*' -o -name '*explore*' -o -name '*process*.env' -o -name '*keepalive*' \) \
    -exec cp -a {} "${STAGE}/stable_entrypoint/" \; 2>/dev/null || true
fi

find "${STAGE}" -type d \( -name build -o -name install -o -name log \) -prune -exec rm -rf {} + 2>/dev/null || true
find "${STAGE}" -type f \( -name '*.bag' -o -name '*.db3' -o -name '*.mcap' -o -name '*.tar.gz' \) -delete 2>/dev/null || true

package_created=NO
if tar -C "${STAGE}" -czf "${PKG}" . >"${LOG_DIR}/logs/export_v8_18_package_tar.log" 2>&1; then
  package_created=YES
fi

if [ -r "${SUMMARY}" ]; then
  tmp="${SUMMARY}.tmp"
  awk -v package_created="${package_created}" '
    BEGIN{done=0}
    /^package_created=/ {print "package_created=" package_created; done=1; next}
    {print}
    END{if(!done) print "package_created=" package_created}
  ' "${SUMMARY}" >"${tmp}" && mv "${tmp}" "${SUMMARY}" 2>/dev/null || true
fi

echo "package_created=${package_created}"
echo "debug_package=${PKG}"
[ "${package_created}" = "YES" ] && exit 0 || exit 1
