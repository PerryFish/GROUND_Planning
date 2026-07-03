#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
ROS_SETUP="/opt/ros/humble/setup.bash"
WS_SETUP="${ROOT}/ros2_ws/install/setup.bash"
WS_LOCAL_SETUP="${ROOT}/ros2_ws/install/local_setup.bash"
REPORT="${ROOT}/reports/U0_host_env_real_home_fix.md"

mkdir -p "${ROOT}/reports"

HOME_BEFORE="${HOME:-}"
DISPLAY_BEFORE="${DISPLAY:-}"
XAUTHORITY_BEFORE="${XAUTHORITY:-}"
XDG_RUNTIME_DIR_BEFORE="${XDG_RUNTIME_DIR:-}"

real_home_from_passwd="$(getent passwd "$(id -un)" 2>/dev/null | cut -d: -f6 || true)"
[ -n "${real_home_from_passwd}" ] || real_home_from_passwd="/home/nuaa"

home_was_polluted=NO
case "${HOME_BEFORE}" in
  "${ROOT}/test-log"*|*"${ROOT}/test-log"*|"")
    home_was_polluted=YES
    ;;
esac
if [ "${HOME_BEFORE}" != "/home/nuaa" ]; then
  home_was_polluted=YES
fi
home_before_report="${HOME_BEFORE}"
if [ "${home_was_polluted}" = "YES" ]; then
  home_before_report="POLLUTED_OR_NON_REAL_HOME"
fi
export HOME="${real_home_from_passwd}"
[ "${HOME}" = "/home/nuaa" ] || export HOME="/home/nuaa"

if [ -n "${DISPLAY_BEFORE}" ]; then export DISPLAY="${DISPLAY_BEFORE}"; else unset DISPLAY; fi
if [ -n "${XAUTHORITY_BEFORE}" ]; then export XAUTHORITY="${XAUTHORITY_BEFORE}"; else unset XAUTHORITY; fi
if [ -n "${XDG_RUNTIME_DIR_BEFORE}" ]; then export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR_BEFORE}"; else unset XDG_RUNTIME_DIR; fi

unset ROS_HOME
unset ROS_LOG_DIR
unset ROS_LOCALHOST_ONLY
unset FASTRTPS_DEFAULT_PROFILES_FILE
unset RMW_FASTRTPS_USE_QOS_FROM_XML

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

export HOME="/home/nuaa"
if [ -n "${DISPLAY_BEFORE}" ]; then export DISPLAY="${DISPLAY_BEFORE}"; else unset DISPLAY; fi
if [ -n "${XAUTHORITY_BEFORE}" ]; then export XAUTHORITY="${XAUTHORITY_BEFORE}"; else unset XAUTHORITY; fi
if [ -n "${XDG_RUNTIME_DIR_BEFORE}" ]; then export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR_BEFORE}"; else unset XDG_RUNTIME_DIR; fi
unset ROS_HOME
unset ROS_LOG_DIR
unset ROS_LOCALHOST_ONLY
unset FASTRTPS_DEFAULT_PROFILES_FILE
unset RMW_FASTRTPS_USE_QOS_FROM_XML

filter_a_dwa_paths() {
  local var_name="$1"
  local current="${!var_name:-}"
  local filtered=""
  local item
  IFS=':' read -r -a parts <<< "${current}"
  for item in "${parts[@]}"; do
    [ -n "${item}" ] || continue
    case "${item}" in
      /home/nuaa/ZHY/A_DWA|/home/nuaa/ZHY/A_DWA/*|*"A_DWA"*) ;;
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
filter_a_dwa_paths LD_LIBRARY_PATH
filter_a_dwa_paths PYTHONPATH

export TURTLEBOT3_MODEL="waffle"
export ROS_DOMAIN_ID="58"
export RMW_IMPLEMENTATION="rmw_fastrtps_cpp"

export GAZEBO_PLUGIN_PATH="/opt/ros/humble/lib:${GAZEBO_PLUGIN_PATH:-}"
export LD_LIBRARY_PATH="/opt/ros/humble/lib:${LD_LIBRARY_PATH:-}"
export GAZEBO_MODEL_PATH="/opt/ros/humble/share/turtlebot3_gazebo/models:/opt/ros/humble/share/turtlebot3_simulations/turtlebot3_gazebo/models:/usr/share/gazebo-11/models"
export GAZEBO_RESOURCE_PATH="/usr/share/gazebo-11:/opt/ros/humble/share:${GAZEBO_RESOURCE_PATH:-}"

env_real_home="FAIL"
[ "${HOME:-}" = "/home/nuaa" ] && env_real_home="PASS"
env_preserves_DISPLAY="PASS"
[ "${DISPLAY:-}" = "${DISPLAY_BEFORE}" ] || env_preserves_DISPLAY="FAIL"
env_preserves_XAUTHORITY="PASS"
[ "${XAUTHORITY:-}" = "${XAUTHORITY_BEFORE}" ] || env_preserves_XAUTHORITY="FAIL"
env_preserves_XDG_RUNTIME_DIR="PASS"
[ "${XDG_RUNTIME_DIR:-}" = "${XDG_RUNTIME_DIR_BEFORE}" ] || env_preserves_XDG_RUNTIME_DIR="FAIL"
host_final_env_clean="PASS"
env | grep -E "ROS|RMW|GAZEBO|AMENT|CMAKE|COLCON|LD_LIBRARY|PYTHONPATH|TURTLEBOT|DISPLAY|XAUTHORITY|XDG|HOME" | grep -q "/home/nuaa/ZHY/A_DWA" && host_final_env_clean="FAIL"

cat >"${REPORT}" <<EOF
# U0 Host Env Real HOME Fix

Generated: $(date -Is)

HOME_before=${home_before_report}
HOME_after=${HOME}
home_was_polluted=${home_was_polluted}
env_real_home=${env_real_home}
env_preserves_DISPLAY=${env_preserves_DISPLAY}
env_preserves_XAUTHORITY=${env_preserves_XAUTHORITY}
env_preserves_XDG_RUNTIME_DIR=${env_preserves_XDG_RUNTIME_DIR}
host_final_env_clean=${host_final_env_clean}
ROS_HOME=${ROS_HOME:-UNSET}
ROS_LOG_DIR=${ROS_LOG_DIR:-UNSET}
ROS_LOCALHOST_ONLY=${ROS_LOCALHOST_ONLY:-UNSET}
FASTRTPS_DEFAULT_PROFILES_FILE=${FASTRTPS_DEFAULT_PROFILES_FILE:-UNSET}
EOF

echo "HOME=${HOME:-}"
echo "DISPLAY=${DISPLAY:-}"
echo "XAUTHORITY=${XAUTHORITY:-}"
echo "XDG_RUNTIME_DIR=${XDG_RUNTIME_DIR:-}"
echo "ROS_DISTRO=${ROS_DISTRO:-}"
echo "ROS_DOMAIN_ID=${ROS_DOMAIN_ID:-}"
echo "ROS_LOCALHOST_ONLY=${ROS_LOCALHOST_ONLY:-}"
echo "RMW_IMPLEMENTATION=${RMW_IMPLEMENTATION:-}"
echo "TURTLEBOT3_MODEL=${TURTLEBOT3_MODEL:-}"
echo "GAZEBO_PLUGIN_PATH=${GAZEBO_PLUGIN_PATH:-}"
echo "GAZEBO_MODEL_PATH=${GAZEBO_MODEL_PATH:-}"
echo "GAZEBO_RESOURCE_PATH=${GAZEBO_RESOURCE_PATH:-}"
echo "LD_LIBRARY_PATH=${LD_LIBRARY_PATH:-}"
echo "AMENT_PREFIX_PATH=${AMENT_PREFIX_PATH:-}"
echo "ROS_HOME=${ROS_HOME:-}"
echo "ROS_LOG_DIR=${ROS_LOG_DIR:-}"
echo "env_real_home=${env_real_home}"
echo "env_preserves_DISPLAY=${env_preserves_DISPLAY}"
echo "env_preserves_XAUTHORITY=${env_preserves_XAUTHORITY}"
echo "env_preserves_XDG_RUNTIME_DIR=${env_preserves_XDG_RUNTIME_DIR}"
echo "host_final_env_clean=${host_final_env_clean}"
