#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORKSPACE_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
RVIZ_CONFIG="${WORKSPACE_ROOT}/rviz/v2_fast_observe.rviz"

if [ ! -f "${RVIZ_CONFIG}" ]; then
  echo "Missing RViz config: ${RVIZ_CONFIG}" >&2
  exit 1
fi

source /opt/ros/humble/setup.bash
if [ -f "${WORKSPACE_ROOT}/ros2_ws/install/setup.bash" ]; then
  source "${WORKSPACE_ROOT}/ros2_ws/install/setup.bash"
fi

export ROS_DOMAIN_ID="${ROS_DOMAIN_ID:-118}"
export ROS_LOCALHOST_ONLY=1
export ROS2CLI_NO_DAEMON=1
export FASTDDS_BUILTIN_TRANSPORTS=UDPv4
export QT_QPA_PLATFORM="${QT_QPA_PLATFORM:-xcb}"

exec rviz2 -d "${RVIZ_CONFIG}"
