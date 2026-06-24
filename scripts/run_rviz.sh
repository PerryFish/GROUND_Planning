#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORKSPACE_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
LOG_DIR="${WORKSPACE_ROOT}/test-log/latest"
LOG_FILE="${LOG_DIR}/rviz.log"
mkdir -p "${LOG_DIR}"

source "${WORKSPACE_ROOT}/scripts/env_ground_explore.sh" >"${LOG_FILE}" 2>&1

RVIZ_CONFIG=""
if [ -f "/opt/ros/humble/share/nav2_bringup/rviz/nav2_default_view.rviz" ]; then
  RVIZ_CONFIG="/opt/ros/humble/share/nav2_bringup/rviz/nav2_default_view.rviz"
fi

{
  echo "started_at=$(date -Is)"
  if [ -n "${RVIZ_CONFIG}" ]; then
    echo "command=\"rviz2 -d ${RVIZ_CONFIG}\""
    exec rviz2 -d "${RVIZ_CONFIG}"
  else
    echo 'command="rviz2"'
    exec rviz2
  fi
} >>"${LOG_FILE}" 2>&1
