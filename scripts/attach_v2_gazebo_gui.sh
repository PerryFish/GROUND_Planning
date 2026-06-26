#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORKSPACE_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

source /opt/ros/humble/setup.bash
if [ -f "${WORKSPACE_ROOT}/ros2_ws/install/setup.bash" ]; then
  source "${WORKSPACE_ROOT}/ros2_ws/install/setup.bash"
fi

export GAZEBO_MASTER_URI="${GROUND_EXPLORE_GAZEBO_MASTER_URI:-http://127.0.0.1:11520}"
export GAZEBO_IP=127.0.0.1
export QT_QPA_PLATFORM="${QT_QPA_PLATFORM:-xcb}"

exec gzclient
