#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LOG_DIR="${ROOT}/test-log/latest"
LOG_FILE="${LOG_DIR}/rviz.log"

mkdir -p "${LOG_DIR}"
# shellcheck disable=SC1091
source "${ROOT}/scripts/env_ground_explore.sh" >>"${LOG_FILE}" 2>&1

{
  echo "# run_rviz"
  date
  echo "DISPLAY=${DISPLAY:-}"
} >>"${LOG_FILE}"

if [ -z "${DISPLAY:-}" ]; then
  echo "DISPLAY_ENVIRONMENT_LIMITATION=YES: DISPLAY is empty" | tee -a "${LOG_FILE}"
fi

rviz_config="$(find "${ROOT}/ros2_ws/src/m-explore-ros2" -name "*.rviz" -type f 2>/dev/null | head -1 || true)"
if [ -n "${rviz_config}" ]; then
  echo "command=rviz2 -d ${rviz_config}" >>"${LOG_FILE}"
  rviz2 -d "${rviz_config}" >>"${LOG_FILE}" 2>&1
else
  echo "command=rviz2" >>"${LOG_FILE}"
  rviz2 >>"${LOG_FILE}" 2>&1
fi
rc=$?

if grep -Eiq "GLX|OpenGL|xcb|could not connect to display|Failed to create" "${LOG_FILE}"; then
  echo "DISPLAY_ENVIRONMENT_LIMITATION=YES" | tee -a "${LOG_FILE}"
fi

exit "${rc}"
