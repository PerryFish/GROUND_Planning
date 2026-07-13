#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
ROS_SETUP="/opt/ros/humble/setup.bash"
WS_SETUP="${ROOT}/ros2_ws/install/local_setup.bash"
FASTDDS_XML="${ROOT}/config/fastdds_udp_only.xml"
CLEAN_GAZEBO_MODEL_PATH="/opt/ros/humble/share/turtlebot3_gazebo/models:/opt/ros/humble/share/turtlebot3_simulations/turtlebot3_gazebo/models:/usr/share/gazebo-11/models"

mkdir -p "${ROOT}/test-log/latest" "${ROOT}/config"
export HOME="${ROOT}/test-log/latest/home"
export ROS_LOG_DIR="${ROOT}/test-log/latest/ros-log"
export ROS_HOME="${ROOT}/test-log/latest/ros-home"
export ROS2CLI_NO_DAEMON=1
mkdir -p "${HOME}" "${ROS_LOG_DIR}" "${ROS_HOME}"

unset AMENT_PREFIX_PATH
unset CMAKE_PREFIX_PATH
unset COLCON_PREFIX_PATH
unset GAZEBO_MODEL_PATH
unset GAZEBO_PLUGIN_PATH
unset GAZEBO_RESOURCE_PATH

if [ -r "${ROS_SETUP}" ]; then
  # shellcheck disable=SC1090
  set +u
  source "${ROS_SETUP}"
  set -u
else
  echo "WARN: ${ROS_SETUP} missing or unreadable"
fi

if [ -r "${WS_SETUP}" ]; then
  # shellcheck disable=SC1090
  set +u
  source "${WS_SETUP}"
  set -u
else
  echo "WARN: ${WS_SETUP} missing or unreadable"
fi

filter_a_dwa_paths() {
  local var_name="$1"
  local current="${!var_name:-}"
  local filtered=""
  local item
  IFS=':' read -r -a parts <<< "${current}"
  for item in "${parts[@]}"; do
    [ -n "${item}" ] || continue
    case "${item}" in
      /home/nuaa/ZHY/A_DWA|/home/nuaa/ZHY/A_DWA/*) ;;
      *)
        if [ -z "${filtered}" ]; then
          filtered="${item}"
        else
          filtered="${filtered}:${item}"
        fi
        ;;
    esac
  done
  export "${var_name}=${filtered}"
}

filter_a_dwa_paths AMENT_PREFIX_PATH
filter_a_dwa_paths CMAKE_PREFIX_PATH
filter_a_dwa_paths COLCON_PREFIX_PATH
filter_a_dwa_paths GAZEBO_MODEL_PATH
filter_a_dwa_paths GAZEBO_PLUGIN_PATH
filter_a_dwa_paths GAZEBO_RESOURCE_PATH

export TURTLEBOT3_MODEL="waffle"
export ROS_DOMAIN_ID="58"
export ROS_LOCALHOST_ONLY="1"

export RMW_IMPLEMENTATION="${GROUND_EXPLORE_VISUAL_RMW:-rmw_fastrtps_cpp}"
if [ "${RMW_IMPLEMENTATION}" = "rmw_fastrtps_cpp" ]; then
  export FASTRTPS_DEFAULT_PROFILES_FILE="${FASTDDS_XML}"
  export RMW_FASTRTPS_USE_QOS_FROM_XML=1
else
  unset FASTRTPS_DEFAULT_PROFILES_FILE
  unset RMW_FASTRTPS_USE_QOS_FROM_XML
fi

export GAZEBO_MODEL_PATH="${CLEAN_GAZEBO_MODEL_PATH}"

clean_env_pollution="PASS"
env_snapshot="$(env | grep -E 'ROS|RMW|FAST|CYCLONE|GAZEBO|AMENT|CMAKE|COLCON|TURTLEBOT|DISPLAY|XDG' || true)"
if printf '%s\n' "${env_snapshot}" | grep -q "/home/nuaa/ZHY/A_DWA"; then
  clean_env_pollution="FAIL"
fi

echo "ROS_DISTRO=${ROS_DISTRO:-}"
echo "ROS_DOMAIN_ID=${ROS_DOMAIN_ID:-}"
echo "ROS_LOCALHOST_ONLY=${ROS_LOCALHOST_ONLY:-}"
echo "RMW_IMPLEMENTATION=${RMW_IMPLEMENTATION:-}"
echo "FASTRTPS_DEFAULT_PROFILES_FILE=${FASTRTPS_DEFAULT_PROFILES_FILE:-}"
echo "RMW_FASTRTPS_USE_QOS_FROM_XML=${RMW_FASTRTPS_USE_QOS_FROM_XML:-}"
echo "CYCLONEDDS_URI=${CYCLONEDDS_URI:-}"
echo "TURTLEBOT3_MODEL=${TURTLEBOT3_MODEL:-}"
echo "GAZEBO_MODEL_PATH=${GAZEBO_MODEL_PATH:-}"
echo "AMENT_PREFIX_PATH=${AMENT_PREFIX_PATH:-}"
echo "CMAKE_PREFIX_PATH=${CMAKE_PREFIX_PATH:-}"
echo "DISPLAY=${DISPLAY:-}"
echo "XDG_SESSION_TYPE=${XDG_SESSION_TYPE:-}"
echo "HOME=${HOME:-}"
echo "ROS_LOG_DIR=${ROS_LOG_DIR:-}"
echo "ROS_HOME=${ROS_HOME:-}"
echo "clean_env_pollution=${clean_env_pollution}"
