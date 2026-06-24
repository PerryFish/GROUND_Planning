#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORKSPACE_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
ROS_WS="${WORKSPACE_ROOT}/ros2_ws"
GROUND_EXPLORE_ORIGINAL_HOME="${HOME:-}"

mkdir -p "${WORKSPACE_ROOT}/test-home" \
  "${WORKSPACE_ROOT}/test-home/.ros" \
  "${WORKSPACE_ROOT}/test-home/.gazebo" \
  "${WORKSPACE_ROOT}/test-log/latest/ros"

export GROUND_EXPLORE_ORIGINAL_HOME
export HOME="${WORKSPACE_ROOT}/test-home"
export ROS_HOME="${WORKSPACE_ROOT}/test-home/.ros"
export ROS_LOG_DIR="${WORKSPACE_ROOT}/test-log/latest/ros"

set +u
source /opt/ros/humble/setup.bash
if [ -f "${ROS_WS}/install/setup.bash" ]; then
  source "${ROS_WS}/install/setup.bash"
else
  echo "WARN: ${ROS_WS}/install/setup.bash not found; build the workspace first." >&2
fi
set -u

export TURTLEBOT3_MODEL=waffle
TB3_GAZEBO_MODELS="/opt/ros/humble/share/turtlebot3_gazebo/models"
if [ -n "${GAZEBO_MODEL_PATH:-}" ]; then
  case ":${GAZEBO_MODEL_PATH}:" in
    *":${TB3_GAZEBO_MODELS}:"*) ;;
    *) export GAZEBO_MODEL_PATH="${TB3_GAZEBO_MODELS}:${GAZEBO_MODEL_PATH}" ;;
  esac
else
  export GAZEBO_MODEL_PATH="${TB3_GAZEBO_MODELS}"
fi

export ROS_DOMAIN_ID=58
export RMW_IMPLEMENTATION=rmw_fastrtps_cpp
export RCUTILS_LOGGING_BUFFERED_STREAM=1
export LIBGL_ALWAYS_SOFTWARE=1
export GALLIUM_DRIVER=llvmpipe
export SVGA_VGPU10=0
export QT_QPA_PLATFORM="${QT_QPA_PLATFORM:-xcb}"

echo "WORKSPACE_ROOT=${WORKSPACE_ROOT}"
echo "ROS_DISTRO=${ROS_DISTRO:-}"
echo "ROS_DOMAIN_ID=${ROS_DOMAIN_ID}"
echo "RMW_IMPLEMENTATION=${RMW_IMPLEMENTATION}"
echo "TURTLEBOT3_MODEL=${TURTLEBOT3_MODEL}"
echo "GAZEBO_MODEL_PATH=${GAZEBO_MODEL_PATH}"
echo "ROS_LOG_DIR=${ROS_LOG_DIR}"
echo "LIBGL_ALWAYS_SOFTWARE=${LIBGL_ALWAYS_SOFTWARE}"
