#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
OUT="${ROOT}/reports/jetson_nano_deployment/JETSON_NANO_ROS_GRAPH_READONLY_CHECK.md"
mkdir -p "${ROOT}/reports/jetson_nano_deployment"

run_cmd() {
  local title="$1"
  shift
  {
    echo
    echo "## ${title}"
    echo
    echo '```text'
    timeout 8s "$@" 2>&1 || true
    echo '```'
  } >>"${OUT}"
}

{
  echo "# Jetson Nano ROS Graph Read-Only Check"
  echo
  echo "generated_at=$(date -Is)"
  echo
  echo "GROUND_EXPLORE_V4_JETSON_NANO_ROS_GRAPH_READONLY_CHECK"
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

run_cmd "ros2 topic list" ros2 topic list
run_cmd "ros2 node list" ros2 node list
run_cmd "ros2 topic info /scan" ros2 topic info /scan
run_cmd "ros2 topic info /odom" ros2 topic info /odom
run_cmd "ros2 topic info /tf" ros2 topic info /tf
run_cmd "ros2 topic info /cmd_vel" ros2 topic info /cmd_vel
run_cmd "ros2 topic info /stereo/left/image_raw" ros2 topic info /stereo/left/image_raw
run_cmd "ros2 topic info /stereo/right/image_raw" ros2 topic info /stereo/right/image_raw

echo "report=${OUT}"

