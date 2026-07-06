#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
ROS_SETUP="/opt/ros/humble/setup.bash"
WS_SETUP="${ROOT}/ros2_ws/install/setup.bash"
WS_LOCAL_SETUP="${ROOT}/ros2_ws/install/local_setup.bash"
CLEAN_GAZEBO_MODEL_PATH="/opt/ros/humble/share/turtlebot3_gazebo/models:/opt/ros/humble/share/turtlebot3_simulations/turtlebot3_gazebo/models:/usr/share/gazebo-11/models"

REAL_HOME_BEFORE="${HOME:-}"
DISPLAY_BEFORE="${DISPLAY:-}"
XAUTHORITY_BEFORE="${XAUTHORITY:-}"
XDG_RUNTIME_DIR_BEFORE="${XDG_RUNTIME_DIR:-}"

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
elif [ -r "${WS_LOCAL_SETUP}" ]; then
  # shellcheck disable=SC1090
  set +u
  source "${WS_LOCAL_SETUP}"
  set -u
else
  echo "WARN: Ground_Explore_v4 workspace setup missing or unreadable"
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

if [ "${GROUND_EXPLORE_FORCE_LOCALHOST:-0}" = "1" ]; then
  export ROS_LOCALHOST_ONLY=1
else
  unset ROS_LOCALHOST_ONLY
fi

export RMW_IMPLEMENTATION="rmw_fastrtps_cpp"
unset FASTRTPS_DEFAULT_PROFILES_FILE
unset RMW_FASTRTPS_USE_QOS_FROM_XML

if [ "${GROUND_EXPLORE_USE_CYCLONE:-0}" = "1" ]; then
  if ros2 pkg prefix rmw_cyclonedds_cpp >/dev/null 2>&1; then
    export RMW_IMPLEMENTATION="rmw_cyclonedds_cpp"
  else
    echo "WARN: GROUND_EXPLORE_USE_CYCLONE=1 but rmw_cyclonedds_cpp is not available"
  fi
fi

if [ "${GROUND_EXPLORE_USE_FASTDDS_UDP_ONLY:-0}" = "1" ]; then
  export RMW_IMPLEMENTATION="rmw_fastrtps_cpp"
  export FASTRTPS_DEFAULT_PROFILES_FILE="${ROOT}/config/fastdds_udp_only.xml"
  export RMW_FASTRTPS_USE_QOS_FROM_XML=1
fi

export GAZEBO_MODEL_PATH="${CLEAN_GAZEBO_MODEL_PATH}"
export GAZEBO_PLUGIN_PATH="/opt/ros/humble/lib${GAZEBO_PLUGIN_PATH:+:${GAZEBO_PLUGIN_PATH}}"
export LD_LIBRARY_PATH="/opt/ros/humble/lib${LD_LIBRARY_PATH:+:${LD_LIBRARY_PATH}}"
export GAZEBO_RESOURCE_PATH="/usr/share/gazebo-11:/opt/ros/humble/share${GAZEBO_RESOURCE_PATH:+:${GAZEBO_RESOURCE_PATH}}"

host_visual_env_clean="PASS"
env_snapshot="$(env | grep -E 'ROS|RMW|FAST|CYCLONE|GAZEBO|AMENT|CMAKE|COLCON|TURTLEBOT|DISPLAY|XAUTHORITY|XDG|HOME' || true)"
if printf '%s\n' "${env_snapshot}" | grep -q "/home/nuaa/ZHY/A_DWA"; then
  host_visual_env_clean="FAIL"
fi

env_preserves_real_HOME="PASS"
[ "${HOME:-}" = "${REAL_HOME_BEFORE}" ] || env_preserves_real_HOME="FAIL"
env_preserves_DISPLAY="PASS"
[ "${DISPLAY:-}" = "${DISPLAY_BEFORE}" ] || env_preserves_DISPLAY="FAIL"
env_preserves_XAUTHORITY="PASS"
[ "${XAUTHORITY:-}" = "${XAUTHORITY_BEFORE}" ] || env_preserves_XAUTHORITY="FAIL"
env_preserves_XDG_RUNTIME_DIR="PASS"
[ "${XDG_RUNTIME_DIR:-}" = "${XDG_RUNTIME_DIR_BEFORE}" ] || env_preserves_XDG_RUNTIME_DIR="FAIL"

echo "HOME=${HOME:-}"
echo "DISPLAY=${DISPLAY:-}"
echo "XAUTHORITY=${XAUTHORITY:-}"
echo "XDG_RUNTIME_DIR=${XDG_RUNTIME_DIR:-}"
echo "XDG_SESSION_TYPE=${XDG_SESSION_TYPE:-}"
echo "ROS_DISTRO=${ROS_DISTRO:-}"
echo "ROS_DOMAIN_ID=${ROS_DOMAIN_ID:-}"
echo "ROS_LOCALHOST_ONLY=${ROS_LOCALHOST_ONLY:-}"
echo "RMW_IMPLEMENTATION=${RMW_IMPLEMENTATION:-}"
echo "FASTRTPS_DEFAULT_PROFILES_FILE=${FASTRTPS_DEFAULT_PROFILES_FILE:-}"
echo "RMW_FASTRTPS_USE_QOS_FROM_XML=${RMW_FASTRTPS_USE_QOS_FROM_XML:-}"
echo "TURTLEBOT3_MODEL=${TURTLEBOT3_MODEL:-}"
echo "GAZEBO_MODEL_PATH=${GAZEBO_MODEL_PATH:-}"
echo "GAZEBO_PLUGIN_PATH=${GAZEBO_PLUGIN_PATH:-}"
echo "GAZEBO_RESOURCE_PATH=${GAZEBO_RESOURCE_PATH:-}"
echo "LD_LIBRARY_PATH=${LD_LIBRARY_PATH:-}"
echo "AMENT_PREFIX_PATH=${AMENT_PREFIX_PATH:-}"
echo "CMAKE_PREFIX_PATH=${CMAKE_PREFIX_PATH:-}"
echo "env_preserves_real_HOME=${env_preserves_real_HOME}"
echo "env_preserves_DISPLAY=${env_preserves_DISPLAY}"
echo "env_preserves_XAUTHORITY=${env_preserves_XAUTHORITY}"
echo "env_preserves_XDG_RUNTIME_DIR=${env_preserves_XDG_RUNTIME_DIR}"
echo "host_visual_env_clean=${host_visual_env_clean}"
