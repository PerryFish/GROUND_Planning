#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
OUT="${ROOT}/reports/jetson_nano_deployment/JETSON_NANO_PREFLIGHT_READONLY_CHECK.md"
mkdir -p "${ROOT}/reports/jetson_nano_deployment"

run_cmd() {
  local title="$1"
  shift
  {
    echo
    echo "## ${title}"
    echo
    echo '```text'
    timeout 10s "$@" 2>&1 || true
    echo '```'
  } >>"${OUT}"
}

{
  echo "# Jetson Nano Preflight Read-Only Check"
  echo
  echo "generated_at=$(date -Is)"
  echo
  echo "GROUND_EXPLORE_V4_JETSON_NANO_PREFLIGHT_READONLY_CHECK"
  echo "root=${ROOT}"
  echo "publishes_cmd_vel=NO"
  echo "starts_nav2=NO"
  echo "starts_slam=NO"
  echo "starts_explore=NO"
  echo "starts_gazebo=NO"
  echo "starts_rviz=NO"
  echo "real_robot_motion_commanded=NO"
  echo
  echo "## Environment"
  echo
  echo '```text'
  echo "ROS_DISTRO=${ROS_DISTRO:-UNSET}"
  echo "ROS_DOMAIN_ID=${ROS_DOMAIN_ID:-UNSET}"
  echo "RMW_IMPLEMENTATION=${RMW_IMPLEMENTATION:-UNSET}"
  echo "ROS_LOCALHOST_ONLY=${ROS_LOCALHOST_ONLY:-UNSET}"
  echo '```'
} >"${OUT}"

run_cmd "uname -a" uname -a
run_cmd "lsb_release -a" lsb_release -a
run_cmd "cat /etc/nv_tegra_release" cat /etc/nv_tegra_release
run_cmd "df -h" df -h
run_cmd "free -h" free -h
run_cmd "lsusb" lsusb
run_cmd "ip addr" ip addr
run_cmd "tegrastats short sample" tegrastats
run_cmd "which ros2" which ros2
run_cmd "ros2 --version" ros2 --version

echo "report=${OUT}"

