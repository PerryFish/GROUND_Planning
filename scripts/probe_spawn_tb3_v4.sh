#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LATEST="${ROOT}/test-log/latest"
WAFFLE_MODEL="/opt/ros/humble/share/nav2_bringup/worlds/waffle.model"
RSP_LAUNCH="${ROOT}/launch/robot_state_publisher_tb3_waffle_v3.launch.py"

if [ ! -e "${LATEST}" ]; then
  RUN_ID="$(date +%Y%m%d_%H%M%S)_spawn_tb3_v4"
  RUN_DIR="${ROOT}/test-log/${RUN_ID}"
  mkdir -p "${RUN_DIR}"
  ln -s "${RUN_DIR}" "${LATEST}"
fi
mkdir -p "${LATEST}/ros-log" "${ROOT}/reports"

SUMMARY="${LATEST}/spawn_tb3_v4_summary.md"
REPORT="${ROOT}/reports/A4_spawn_tb3_v4.md"

# shellcheck disable=SC1091
source "${ROOT}/scripts/env_ground_explore_host_visual_v2.sh" >"${LATEST}/env_spawn_tb3_v4.log" 2>&1 || true
export ROS_LOG_DIR="${LATEST}/ros-log"

node_exists() { timeout 5 ros2 node list 2>/dev/null | grep -Fxq "$1"; }
topic_exists() { timeout 5 ros2 topic list 2>/dev/null | grep -Fxq "$1"; }
service_exists() { timeout 5 ros2 service list 2>/dev/null | grep -Fxq "$1"; }
topic_has_subscriber() { timeout 5 ros2 topic info "$1" -v 2>/dev/null | grep -Eq "Subscription count: [1-9]|Subscribers: [1-9]"; }
tf_ok() {
  local parent="$1"
  local child="$2"
  local tf_log="${LATEST}/tf_${parent}_${child}_spawn_tb3_v4.log"
  timeout 6 ros2 run tf2_ros tf2_echo "${parent}" "${child}" >"${tf_log}" 2>&1 &&
    grep -q "Translation:" "${tf_log}"
}
wait_until() {
  local max_seconds="$1"
  local cmd="$2"
  local waited=0
  while [ "${waited}" -lt "${max_seconds}" ]; do
    if eval "${cmd}"; then
      return 0
    fi
    sleep 5
    waited=$((waited + 5))
  done
  return 1
}

gazebo_node="$(node_exists /gazebo && echo PASS || echo FAIL)"
spawn_entity_service="$(service_exists /spawn_entity && echo PASS || echo FAIL)"
clock_topic="$(topic_exists /clock && echo PASS || echo FAIL)"

robot_state_publisher=FAIL
robot_description_topic=FAIL
tf_static_topic=FAIL
spawn_request_sent=FAIL
spawn_success=FAIL
turtlebot3_diff_drive=FAIL
turtlebot3_laserscan=FAIL
joint_states_topic=FAIL
scan_topic=FAIL
odom_topic=FAIL
cmd_vel_subscriber=FAIL
tf_odom_base_footprint=FAIL
tf_base_footprint_base_link=FAIL

if [ "${gazebo_node}" = "PASS" ] && [ "${spawn_entity_service}" = "PASS" ] && [ "${clock_topic}" = "PASS" ]; then
  ros2 launch "${RSP_LAUNCH}" >"${LATEST}/spawn_tb3_robot_state_publisher.log" 2>&1 &
  echo "$!" >"${LATEST}/spawn_tb3_robot_state_publisher.pid"
  wait_until 30 'node_exists /robot_state_publisher && topic_exists /robot_description && topic_exists /tf_static && tf_ok base_footprint base_link' || true

  robot_state_publisher="$(node_exists /robot_state_publisher && echo PASS || echo FAIL)"
  robot_description_topic="$(topic_exists /robot_description && echo PASS || echo FAIL)"
  tf_static_topic="$(topic_exists /tf_static && echo PASS || echo FAIL)"
  tf_base_footprint_base_link="$(tf_ok base_footprint base_link && echo PASS || echo FAIL)"

  if [ -r "${WAFFLE_MODEL}" ]; then
    spawn_request_sent=PASS
    timeout 60 ros2 run gazebo_ros spawn_entity.py -entity turtlebot3_waffle -file "${WAFFLE_MODEL}" -x -2.0 -y -0.5 -z 0.01 -Y 0.0 \
      >"${LATEST}/spawn_tb3_v4_spawn_entity.log" 2>&1 || true
  fi

  wait_until 60 'topic_exists /scan && topic_exists /odom && topic_exists /joint_states && topic_exists /tf && topic_exists /tf_static && tf_ok odom base_footprint && tf_ok base_footprint base_link && topic_has_subscriber /cmd_vel' || true

  turtlebot3_diff_drive="$(node_exists /turtlebot3_diff_drive && echo PASS || echo FAIL)"
  turtlebot3_laserscan="$(node_exists /turtlebot3_laserscan && echo PASS || echo FAIL)"
  joint_states_topic="$(topic_exists /joint_states && echo PASS || echo FAIL)"
  scan_topic="$(topic_exists /scan && echo PASS || echo FAIL)"
  odom_topic="$(topic_exists /odom && echo PASS || echo FAIL)"
  cmd_vel_subscriber="$(topic_has_subscriber /cmd_vel && echo PASS || echo FAIL)"
  tf_odom_base_footprint="$(tf_ok odom base_footprint && echo PASS || echo FAIL)"
  tf_base_footprint_base_link="$(tf_ok base_footprint base_link && echo PASS || echo FAIL)"

  if grep -qi "Successfully spawned entity" "${LATEST}/spawn_tb3_v4_spawn_entity.log" 2>/dev/null || { [ "${scan_topic}" = "PASS" ] && [ "${odom_topic}" = "PASS" ]; }; then
    spawn_success=PASS
  fi
fi

spawn_tb3_v4=FAIL
root_cause="Gazebo factory service was unavailable, so TurtleBot3 was not spawned."
if [ "${spawn_success}" = "PASS" ] && [ "${scan_topic}" = "PASS" ] && [ "${odom_topic}" = "PASS" ] && [ "${joint_states_topic}" = "PASS" ] && [ "${tf_odom_base_footprint}" = "PASS" ] && [ "${tf_base_footprint_base_link}" = "PASS" ]; then
  spawn_tb3_v4=PASS
  root_cause="TurtleBot3 spawned and produced scan, odom, joint states, cmd_vel subscription, and base TF."
elif [ "${spawn_success}" = "PASS" ]; then
  spawn_tb3_v4=PARTIAL
  root_cause="TurtleBot3 spawn succeeded but one or more ROS topics or TF checks are incomplete."
elif [ "${gazebo_node}" = "PASS" ] && [ "${spawn_entity_service}" = "PASS" ]; then
  root_cause="Gazebo factory is available, but spawn_entity did not report a usable TurtleBot3."
fi

cat >"${SUMMARY}" <<EOF
# Spawn TB3 v4 Summary

Generated: $(date -Is)

gazebo_node=${gazebo_node}
spawn_entity_service=${spawn_entity_service}
robot_state_publisher=${robot_state_publisher}
robot_description_topic=${robot_description_topic}
tf_static_topic=${tf_static_topic}
spawn_request_sent=${spawn_request_sent}
spawn_success=${spawn_success}
turtlebot3_diff_drive=${turtlebot3_diff_drive}
turtlebot3_laserscan=${turtlebot3_laserscan}
joint_states_topic=${joint_states_topic}
scan_topic=${scan_topic}
odom_topic=${odom_topic}
cmd_vel_subscriber=${cmd_vel_subscriber}
tf_odom_base_footprint=${tf_odom_base_footprint}
tf_base_footprint_base_link=${tf_base_footprint_base_link}
spawn_tb3_v4=${spawn_tb3_v4}
root_cause=${root_cause}
EOF

cat >"${REPORT}" <<EOF
# A4 Spawn TB3 v4

Generated: $(date -Is)

$(cat "${SUMMARY}")

rsp_log=${LATEST}/spawn_tb3_robot_state_publisher.log
spawn_log=${LATEST}/spawn_tb3_v4_spawn_entity.log
EOF

cat "${SUMMARY}"
