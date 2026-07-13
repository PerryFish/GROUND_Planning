#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
REPORT_DIR="${ROOT}/reports/jetson_nano_deployment"
OUT="${REPORT_DIR}/JETSON_NANO_ROS_ENV_V1.md"
RUN_DIR="${JETSON_NANO_RUN_DIR:-}"
mkdir -p "${REPORT_DIR}" "${RUN_DIR:-${REPORT_DIR}}"

run_cmd() {
  local title="$1"
  shift
  {
    echo
    echo "## ${title}"
    echo
    echo '```text'
    timeout 20s "$@" 2>&1 || true
    echo '```'
  } >>"${OUT}"
}

ros2_available=NO
command -v ros2 >/dev/null 2>&1 && ros2_available=YES
ros_version="$(timeout 5s ros2 --version 2>/dev/null | head -1 || echo UNKNOWN)"
nav2_available=NO
slam_toolbox_available=NO
robot_localization_available=NO
tf2_tools_available=NO
camera_tools_available=NO
if [ "${ros2_available}" = "YES" ]; then
  pkg_list="$(timeout 20s ros2 pkg list 2>/dev/null || true)"
  echo "${pkg_list}" | grep -q '^nav2_' && nav2_available=YES
  echo "${pkg_list}" | grep -q '^slam_toolbox$' && slam_toolbox_available=YES
  echo "${pkg_list}" | grep -q '^robot_localization$' && robot_localization_available=YES
  echo "${pkg_list}" | grep -q '^tf2_tools$' && tf2_tools_available=YES
  echo "${pkg_list}" | grep -Eq '^(image_transport|cv_bridge|camera_info_manager)$' && camera_tools_available=YES
fi
result=PASS
[ "${ros2_available}" = "NO" ] && result=FAIL
[ "${ros2_available}" = "YES" ] && [ "${ROS_DISTRO:-UNKNOWN}" != "humble" ] && result=PARTIAL

{
  echo "# Jetson Nano ROS Environment V1"
  echo
  echo "generated_at=$(date -Is)"
  echo
  echo "JETSON_NANO_ROS_ENV_V1"
  echo "ros2_available=${ros2_available}"
  echo "ros_distro=${ROS_DISTRO:-UNKNOWN}"
  echo "ros_version=${ros_version}"
  echo "ros_domain_id=${ROS_DOMAIN_ID:-UNSET}"
  echo "rmw_implementation=${RMW_IMPLEMENTATION:-UNSET}"
  echo "ros_localhost_only=${ROS_LOCALHOST_ONLY:-UNSET}"
  echo "nav2_available=${nav2_available}"
  echo "slam_toolbox_available=${slam_toolbox_available}"
  echo "robot_localization_available=${robot_localization_available}"
  echo "tf2_tools_available=${tf2_tools_available}"
  echo "camera_tools_available=${camera_tools_available}"
  echo "ros_env_result=${result}"
  echo
  echo "## Safety"
  echo
  echo "This script is read-only and does not start ROS nodes."
} >"${OUT}"

run_cmd "which ros2" which ros2
run_cmd "ros2 --version" ros2 --version
run_cmd "ROS environment" sh -c "echo ROS_DISTRO=${ROS_DISTRO:-UNSET}; echo ROS_DOMAIN_ID=${ROS_DOMAIN_ID:-UNSET}; echo RMW_IMPLEMENTATION=${RMW_IMPLEMENTATION:-UNSET}; echo ROS_LOCALHOST_ONLY=${ROS_LOCALHOST_ONLY:-UNSET}"
run_cmd "env ROS/RMW/DDS" sh -c "env | grep -E 'ROS|RMW|DDS|FAST|CYCLONE' || true"
run_cmd "selected package availability" sh -c "ros2 pkg list 2>/dev/null | grep -E 'nav2|slam_toolbox|robot_localization|tf2|robot_state_publisher|image_transport|cv_bridge' || true"
run_cmd "ros2 doctor --report" ros2 doctor --report

[ -n "${RUN_DIR}" ] && cp -a "${OUT}" "${RUN_DIR}/" 2>/dev/null || true
echo "report=${OUT}"

