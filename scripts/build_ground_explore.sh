#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORKSPACE_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
ROS_WS="${WORKSPACE_ROOT}/ros2_ws"

if [ ! -f /opt/ros/humble/setup.bash ]; then
  echo "ERROR: /opt/ros/humble/setup.bash not found. Install ROS2 Humble first." >&2
  exit 1
fi

set +u
source /opt/ros/humble/setup.bash
set -u

cd "${ROS_WS}"
colcon build --symlink-install --packages-up-to explore_lite

set +u
source "${ROS_WS}/install/setup.bash"
set -u

ros2 pkg list | grep -E "explore|explore_lite|explore_lite_msgs"
