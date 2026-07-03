#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
ROS_SETUP="/opt/ros/humble/setup.bash"
WS_SETUP="${ROOT}/ros2_ws/install/setup.bash"
CLEAN_GAZEBO_MODEL_PATH="/opt/ros/humble/share/turtlebot3_gazebo/models:/opt/ros/humble/share/turtlebot3_simulations/turtlebot3_gazebo/models:/usr/share/gazebo-11/models"

mkdir -p "${ROOT}/test-log/latest"
export HOME="${ROOT}/test-log/latest/home"
export ROS_LOG_DIR="${ROOT}/test-log/latest/ros-log"
export ROS_HOME="${ROOT}/test-log/latest/ros-home"
export ROS2CLI_NO_DAEMON=1
mkdir -p "${HOME}" "${ROS_LOG_DIR}" "${ROS_HOME}"

if [ -f "${ROS_SETUP}" ]; then
  # Start from the system Humble environment to avoid inheriting unrelated workspaces.
  unset AMENT_PREFIX_PATH COLCON_PREFIX_PATH CMAKE_PREFIX_PATH
  # shellcheck disable=SC1090
  set +u
  source "${ROS_SETUP}"
  set -u
  export AMENT_PREFIX_PATH="/opt/ros/humble"
  export COLCON_PREFIX_PATH="/opt/ros/humble"
  export CMAKE_PREFIX_PATH="/opt/ros/humble"
else
  echo "WARN: ${ROS_SETUP} not found"
fi

if [ -r "${WS_SETUP}" ]; then
  # shellcheck disable=SC1090
  set +u
  source "${WS_SETUP}"
  set -u
else
  echo "WARN: ${WS_SETUP} missing or unreadable; m-explore packages may be unavailable"
fi

export TURTLEBOT3_MODEL="waffle"
export ROS_DOMAIN_ID="58"
export RMW_IMPLEMENTATION="rmw_fastrtps_cpp"
export ROS_LOCALHOST_ONLY="1"

gazebo_model_path_polluted="NO"
case ":${GAZEBO_MODEL_PATH:-}:" in
  *":/home/nuaa/ZHY/A_DWA/install/turtlebot3_gazebo"*|*":/home/nuaa/ZHY/A_DWA/install/turtlebot3_gazebo/"*)
    gazebo_model_path_polluted="YES"
    ;;
esac

prepend_gazebo_model_path() {
  local p="$1"
  if [ -z "${GAZEBO_MODEL_PATH:-}" ]; then
    export GAZEBO_MODEL_PATH="${p}"
  else
    case ":${GAZEBO_MODEL_PATH}:" in
      *":${p}:"*) ;;
      *) export GAZEBO_MODEL_PATH="${p}:${GAZEBO_MODEL_PATH}" ;;
    esac
  fi
}

if [ "${GROUND_EXPLORE_CLEAN_GAZEBO_PATH:-0}" = "1" ]; then
  export GAZEBO_MODEL_PATH="${CLEAN_GAZEBO_MODEL_PATH}"
else
  prepend_gazebo_model_path "/usr/share/gazebo-11/models"
  prepend_gazebo_model_path "/opt/ros/humble/share/turtlebot3_simulations/turtlebot3_gazebo/models"
  prepend_gazebo_model_path "/opt/ros/humble/share/turtlebot3_gazebo/models"
fi

echo "ROS_DISTRO=${ROS_DISTRO:-}"
echo "ROS_DOMAIN_ID=${ROS_DOMAIN_ID:-}"
echo "RMW_IMPLEMENTATION=${RMW_IMPLEMENTATION:-}"
echo "ROS_LOCALHOST_ONLY=${ROS_LOCALHOST_ONLY:-}"
echo "TURTLEBOT3_MODEL=${TURTLEBOT3_MODEL:-}"
echo "GAZEBO_MODEL_PATH=${GAZEBO_MODEL_PATH:-}"
echo "gazebo_model_path_polluted=${gazebo_model_path_polluted}"
echo "DISPLAY=${DISPLAY:-}"
echo "AMENT_PREFIX_PATH=${AMENT_PREFIX_PATH:-}"
echo "HOME=${HOME:-}"
echo "ROS_LOG_DIR=${ROS_LOG_DIR:-}"
echo "ROS_HOME=${ROS_HOME:-}"
echo "ROS2CLI_NO_DAEMON=${ROS2CLI_NO_DAEMON:-}"
