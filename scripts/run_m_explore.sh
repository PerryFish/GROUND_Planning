#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORKSPACE_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
LOG_DIR="${WORKSPACE_ROOT}/test-log/latest"
LOG_FILE="${LOG_DIR}/m_explore.log"
mkdir -p "${LOG_DIR}"

source "${WORKSPACE_ROOT}/scripts/env_ground_explore.sh" >"${LOG_FILE}" 2>&1

wait_for_topic() {
  local topic="$1"
  local timeout_s="${2:-120}"
  local start
  start="$(date +%s)"
  echo "waiting_for_topic=${topic}" >>"${LOG_FILE}"
  while true; do
    if ros2 topic list 2>>"${LOG_FILE}" | grep -Fxq "${topic}"; then
      echo "topic_ready=${topic}" >>"${LOG_FILE}"
      return 0
    fi
    if [ $(( $(date +%s) - start )) -ge "${timeout_s}" ]; then
      echo "topic_timeout=${topic}" >>"${LOG_FILE}"
      return 1
    fi
    sleep 2
  done
}

wait_for_action() {
  local action="$1"
  local timeout_s="${2:-160}"
  local start
  start="$(date +%s)"
  echo "waiting_for_action=${action}" >>"${LOG_FILE}"
  while true; do
    if ros2 action list 2>>"${LOG_FILE}" | grep -Fxq "${action}"; then
      echo "action_ready=${action}" >>"${LOG_FILE}"
      return 0
    fi
    if [ $(( $(date +%s) - start )) -ge "${timeout_s}" ]; then
      echo "action_timeout=${action}" >>"${LOG_FILE}"
      return 1
    fi
    sleep 2
  done
}

wait_for_topic /map 160
wait_for_topic /tf 160
wait_for_topic /scan 160
wait_for_topic /odom 160
wait_for_action /navigate_to_pose 180

{
  echo 'command="ros2 launch explore_lite explore.launch.py"'
  echo "started_at=$(date -Is)"
  exec ros2 launch explore_lite explore.launch.py
} >>"${LOG_FILE}" 2>&1
