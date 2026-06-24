#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORKSPACE_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
LOG_DIR="${WORKSPACE_ROOT}/test-log/latest"
LOG_FILE="${LOG_DIR}/tb3_nav2_slam.log"
mkdir -p "${LOG_DIR}"

{
  echo "# tb3_nav2_slam"
  echo "started_at=$(date -Is)"
  echo 'command="ros2 launch nav2_bringup tb3_simulation_launch.py slam:=True use_rviz:=False headless:=True"'
  source "${WORKSPACE_ROOT}/scripts/env_ground_explore.sh"
  unset DISPLAY
  export QT_QPA_PLATFORM=offscreen
  exec ros2 launch nav2_bringup tb3_simulation_launch.py slam:=True use_rviz:=False headless:=True
} >"${LOG_FILE}" 2>&1
