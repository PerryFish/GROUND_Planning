#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORKSPACE_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
RUNTIME_DIR="${WORKSPACE_ROOT}/runtime/restore_visual"
FASTDDS_PROFILE_FILE="${RUNTIME_DIR}/fastdds_domain318.xml"

ROS_DOMAIN_ID_VALUE="${GROUND_EXPLORE_ROS_DOMAIN_ID:-318}"
GAZEBO_MASTER_URI_VALUE="${GROUND_EXPLORE_GAZEBO_MASTER_URI:-http://127.0.0.1:11510}"
TIMEOUT_S="${GROUND_EXPLORE_READY_TIMEOUT_S:-12}"

setup_env() {
  set +u
  source /opt/ros/humble/setup.bash
  if [ -f "${WORKSPACE_ROOT}/ros2_ws/install/setup.bash" ]; then
    source "${WORKSPACE_ROOT}/ros2_ws/install/setup.bash"
  fi
  set -u
  export ROS_DOMAIN_ID="${ROS_DOMAIN_ID_VALUE}"
  export GAZEBO_MASTER_URI="${GAZEBO_MASTER_URI_VALUE}"
  export GAZEBO_IP="${GROUND_EXPLORE_GAZEBO_IP:-127.0.0.1}"
  export TURTLEBOT3_MODEL="${TURTLEBOT3_MODEL:-waffle}"
  if [ -d "/opt/ros/humble/share/rmw_cyclonedds_cpp" ]; then
    export RMW_IMPLEMENTATION=rmw_cyclonedds_cpp
    unset FASTRTPS_DEFAULT_PROFILES_FILE
  else
    export RMW_IMPLEMENTATION=rmw_fastrtps_cpp
    export FASTRTPS_DEFAULT_PROFILES_FILE="${FASTDDS_PROFILE_FILE}"
  fi
  export GROUND_EXPLORE_ORIGINAL_HOME="${GROUND_EXPLORE_ORIGINAL_HOME:-${HOME:-}}"
  export HOME="${WORKSPACE_ROOT}/test-home"
  export ROS_HOME="${WORKSPACE_ROOT}/test-home/.ros"
  export ROS_LOG_DIR="${WORKSPACE_ROOT}/test-log/latest/ros"
  mkdir -p "${ROS_HOME}" "${HOME}/.gazebo" "${ROS_LOG_DIR}"
}

topic_exists() {
  local topic="$1"
  setup_env
  timeout "${TIMEOUT_S}s" ros2 topic list -t --no-daemon --spin-time 2 | grep -Eq "^${topic//\//\\/} \\[[^]]+\\]$"
}

action_exists() {
  local action="$1"
  setup_env
  timeout "${TIMEOUT_S}s" ros2 topic list -t --no-daemon --spin-time 2 | grep -Eq "^${action//\//\\/}/_action/status \\[[^]]+\\]$"
}

check_topic() {
  local topic="$1"
  if topic_exists "${topic}"; then
    printf '%s\tYES\n' "${topic}"
    return 0
  fi
  printf '%s\tNO\n' "${topic}"
  return 1
}

check_action() {
  local action="$1"
  if action_exists "${action}"; then
    printf '%s\tYES\n' "${action}"
    return 0
  fi
  printf '%s\tNO\n' "${action}"
  return 1
}

status=0
check_topic /map || status=1
check_topic /scan || status=1
check_topic /odom || status=1
check_topic /tf || status=1
check_topic /tf_static || status=1
check_topic /robot_description || status=1
check_action /navigate_to_pose || status=1

exit "${status}"
