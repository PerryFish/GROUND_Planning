#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORKSPACE_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
TIMESTAMP="$(date +%Y%m%d_%H%M%S)"
OUT_DIR="${WORKSPACE_ROOT}/test-log/v2_benchmark_${TIMESTAMP}"
mkdir -p "${OUT_DIR}"

source /opt/ros/humble/setup.bash
if [ -f "${WORKSPACE_ROOT}/ros2_ws/install/setup.bash" ]; then
  source "${WORKSPACE_ROOT}/ros2_ws/install/setup.bash"
fi

export ROS_DOMAIN_ID="${ROS_DOMAIN_ID:-118}"
export ROS_LOCALHOST_ONLY=1
export ROS2CLI_NO_DAEMON=1

python3 "${WORKSPACE_ROOT}/scripts/record_v2_exploration_metrics.py" "${OUT_DIR}"
