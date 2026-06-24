#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORKSPACE_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

if [ ! -f /opt/ros/humble/setup.bash ]; then
  echo "ERROR: /opt/ros/humble/setup.bash not found. Install ROS2 Humble first." >&2
  exit 1
fi

set +u
source /opt/ros/humble/setup.bash
set -u

APT_PACKAGES=(
  python3-colcon-common-extensions
  python3-rosdep
  python3-vcstool
  ros-humble-navigation2
  ros-humble-nav2-bringup
  ros-humble-slam-toolbox
  ros-humble-turtlebot3
  ros-humble-turtlebot3-gazebo
  ros-humble-turtlebot3-msgs
  ros-humble-turtlebot3-description
  ros-humble-xacro
  ros-humble-tf-transformations
  ros-humble-rviz2
)

echo "WORKSPACE_ROOT=${WORKSPACE_ROOT}"
if sudo -n true >/dev/null 2>&1; then
  sudo apt update
  sudo apt install -y "${APT_PACKAGES[@]}"
  sudo rosdep init 2>/dev/null || true
else
  echo "WARN: sudo is not available non-interactively."
  echo "Run this manually if dependencies are missing:"
  printf 'sudo apt update && sudo apt install -y'
  printf ' %q' "${APT_PACKAGES[@]}"
  printf '\n'
fi

rosdep update || true
cd "${WORKSPACE_ROOT}/ros2_ws"
rosdep install --from-paths src --ignore-src -r -y || {
  echo "WARN: rosdep install did not complete. Check the apt command above." >&2
  exit 0
}
