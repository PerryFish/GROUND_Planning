#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LATEST="${ROOT}/test-log/latest"
if [ -n "${GROUND_EXPLORE_RUN_DIR:-}" ]; then
  mkdir -p "${GROUND_EXPLORE_RUN_DIR}"
  rm -f "${LATEST}"
  ln -s "${GROUND_EXPLORE_RUN_DIR}" "${LATEST}"
elif [ ! -e "${LATEST}" ]; then
  RUN_DIR="${ROOT}/test-log/$(date +%Y%m%d_%H%M%S)_repair_tb3_body_tf"
  mkdir -p "${RUN_DIR}"
  ln -s "${RUN_DIR}" "${LATEST}"
fi
mkdir -p "${LATEST}/repair_tb3" "${LATEST}/ros-log"
SUMMARY="${LATEST}/repair_tb3_body_tf_and_spawn_summary.md"
RSP_LAUNCH="${ROOT}/launch/robot_state_publisher_tb3_waffle_v3.launch.py"
WAFFLE_MODEL="/opt/ros/humble/share/nav2_bringup/worlds/waffle.model"

# shellcheck disable=SC1091
source "${ROOT}/scripts/env_ground_explore_host_final.sh" >"${LATEST}/repair_tb3/env.log" 2>&1 || true
export ROS_LOG_DIR="${LATEST}/ros-log"

node_exists() { timeout 5 ros2 node list 2>/dev/null | grep -Fxq "$1"; }
topic_exists() { timeout 5 ros2 topic list 2>/dev/null | grep -Fxq "$1"; }
service_exists() { timeout 5 ros2 service list 2>/dev/null | grep -Fxq "$1"; }
topic_has_subscriber() { timeout 5 ros2 topic info "$1" -v 2>/dev/null | grep -Eq "Subscription count: [1-9]|Subscribers: [1-9]"; }
tf_ok() {
  local parent="$1"
  local child="$2"
  local log="${LATEST}/repair_tb3/tf_${parent}_${child}_$(date +%s%N).log"
  timeout 8 ros2 run tf2_ros tf2_echo "${parent}" "${child}" >"${log}" 2>&1 &&
    grep -q "Translation:" "${log}"
}

collect_state() {
  local prefix="$1"
  eval "${prefix}_gazebo_node=\"$(node_exists /gazebo && echo PASS || echo FAIL)\""
  eval "${prefix}_spawn_entity_service=\"$(service_exists /spawn_entity && echo PASS || echo FAIL)\""
  eval "${prefix}_delete_entity_service=\"$(service_exists /delete_entity && echo PASS || echo FAIL)\""
  eval "${prefix}_robot_description_topic=\"$(topic_exists /robot_description && echo PASS || echo FAIL)\""
  eval "${prefix}_joint_states_topic=\"$(topic_exists /joint_states && echo PASS || echo FAIL)\""
  eval "${prefix}_scan_topic=\"$(topic_exists /scan && echo PASS || echo FAIL)\""
  eval "${prefix}_odom_topic=\"$(topic_exists /odom && echo PASS || echo FAIL)\""
  eval "${prefix}_tf_topic=\"$(topic_exists /tf && echo PASS || echo FAIL)\""
  eval "${prefix}_tf_static_topic=\"$(topic_exists /tf_static && echo PASS || echo FAIL)\""
  eval "${prefix}_map_topic=\"$(topic_exists /map && echo PASS || echo FAIL)\""
  eval "${prefix}_clock_topic=\"$(topic_exists /clock && echo PASS || echo FAIL)\""
  eval "${prefix}_cmd_vel_subscriber=\"$(topic_has_subscriber /cmd_vel && echo PASS || echo FAIL)\""
  eval "${prefix}_tf_odom_base_footprint=\"$(tf_ok odom base_footprint && echo PASS || echo FAIL)\""
  eval "${prefix}_tf_base_footprint_base_link=\"$(tf_ok base_footprint base_link && echo PASS || echo FAIL)\""
  eval "${prefix}_tf_map_odom=\"$(tf_ok map odom && echo PASS || echo FAIL)\""
  eval "${prefix}_tf_map_base=\"$(tf_ok map base_footprint && echo PASS || echo FAIL)\""
}

detect_root() {
  if [ "${before_map_topic}" = "PASS" ] && [ "${before_scan_topic}" = "FAIL" ] && [ "${before_odom_topic}" = "FAIL" ]; then
    echo "TB3_NOT_SPAWNED"
  elif [ "${before_robot_description_topic}" = "FAIL" ] || [ "${before_tf_static_topic}" = "FAIL" ]; then
    echo "ROBOT_STATE_PUBLISHER_MISSING"
  elif [ "${before_scan_topic}" = "PASS" ] && [ "${before_odom_topic}" = "FAIL" ]; then
    echo "DIFF_DRIVE_ODOM_PLUGIN_MISSING"
  elif [ "${before_odom_topic}" = "PASS" ] && [ "${before_tf_odom_base_footprint}" = "FAIL" ]; then
    echo "ODOM_TF_NOT_PUBLISHED"
  elif [ "${before_tf_odom_base_footprint}" = "PASS" ] && [ "${before_tf_base_footprint_base_link}" = "FAIL" ]; then
    echo "BASE_STATIC_TF_MISSING"
  elif [ "${before_tf_map_odom}" = "PASS" ] && [ "${before_tf_map_base}" = "FAIL" ]; then
    echo "BASE_TF_CHAIN_BROKEN"
  else
    echo "UNKNOWN"
  fi
}

start_rsp() {
  ros2 launch "${RSP_LAUNCH}" >"${LATEST}/repair_tb3/robot_state_publisher_repair.log" 2>&1 &
  echo "$!" >"${LATEST}/repair_tb3/robot_state_publisher_repair.pid"
}

repair_robot_state_publisher=SKIP
repair_respawn_tb3=SKIP

collect_state before
detected_root="$(detect_root)"

case "${detected_root}" in
  ROBOT_STATE_PUBLISHER_MISSING|BASE_STATIC_TF_MISSING|BASE_TF_CHAIN_BROKEN)
    repair_robot_state_publisher=RUN
    pkill -x robot_state_publisher >/dev/null 2>&1 || true
    sleep 2
    if [ -r "${RSP_LAUNCH}" ]; then
      start_rsp
    else
      repair_robot_state_publisher=FAIL
    fi
    ;;
esac

if { [ "${detected_root}" = "TB3_NOT_SPAWNED" ] || { [ "${before_spawn_entity_service}" = "PASS" ] && [ "${before_scan_topic}" = "FAIL" ] && [ "${before_odom_topic}" = "FAIL" ]; }; } && [ "${before_spawn_entity_service}" = "PASS" ]; then
  repair_respawn_tb3=RUN
  if service_exists /delete_entity; then
    timeout 15 ros2 service call /delete_entity gazebo_msgs/srv/DeleteEntity "{name: 'turtlebot3_waffle'}" >"${LATEST}/repair_tb3/delete_entity.log" 2>&1 || true
    sleep 3
  fi
  timeout 60 ros2 run gazebo_ros spawn_entity.py -entity turtlebot3_waffle -file "${WAFFLE_MODEL}" -x -2.0 -y -0.5 -z 0.01 -Y 0.0 >"${LATEST}/repair_tb3/spawn_entity.log" 2>&1 || repair_respawn_tb3=FAIL
fi

sleep 60
collect_state after

repair_tb3_body_tf_and_spawn=FAIL
if [ "${after_robot_description_topic}" = "PASS" ] &&
   [ "${after_joint_states_topic}" = "PASS" ] &&
   [ "${after_scan_topic}" = "PASS" ] &&
   [ "${after_odom_topic}" = "PASS" ] &&
   [ "${after_tf_odom_base_footprint}" = "PASS" ] &&
   [ "${after_tf_base_footprint_base_link}" = "PASS" ] &&
   [ "${after_tf_map_base}" = "PASS" ]; then
  repair_tb3_body_tf_and_spawn=PASS
elif [ "${after_robot_description_topic}" = "PASS" ] || [ "${after_scan_topic}" = "PASS" ] || [ "${after_odom_topic}" = "PASS" ] || [ "${after_tf_base_footprint_base_link}" = "PASS" ]; then
  repair_tb3_body_tf_and_spawn=PARTIAL
fi

root_cause="Unknown body TF/spawn failure; inspect repair_tb3 logs."
case "${detected_root}" in
  TB3_NOT_SPAWNED) root_cause="Map exists but TB3 scan/odom are missing, so the simulated robot likely was not spawned into Gazebo." ;;
  ROBOT_STATE_PUBLISHER_MISSING) root_cause="robot_state_publisher or /robot_description/tf_static is missing, so fixed body frames are unavailable." ;;
  DIFF_DRIVE_ODOM_PLUGIN_MISSING) root_cause="/scan exists but /odom is missing, pointing to Gazebo diff_drive odom plugin startup failure." ;;
  ODOM_TF_NOT_PUBLISHED) root_cause="/odom exists but odom -> base_footprint TF is not published; dynamic odom TF is broken and was not faked." ;;
  BASE_STATIC_TF_MISSING) root_cause="odom -> base_footprint exists but base_footprint -> base_link is missing; robot_state_publisher fixed TF is broken." ;;
  BASE_TF_CHAIN_BROKEN) root_cause="map -> odom exists but map -> base is broken because the base body TF chain is incomplete." ;;
esac

cat >"${SUMMARY}" <<EOF
# Repair TB3 Body TF And Spawn Summary

Generated: $(date -Is)

before_robot_description_topic=${before_robot_description_topic}
before_joint_states_topic=${before_joint_states_topic}
before_scan_topic=${before_scan_topic}
before_odom_topic=${before_odom_topic}
before_tf_odom_base_footprint=${before_tf_odom_base_footprint}
before_tf_base_footprint_base_link=${before_tf_base_footprint_base_link}
before_tf_map_base=${before_tf_map_base}
detected_root=${detected_root}
repair_robot_state_publisher=${repair_robot_state_publisher}
repair_respawn_tb3=${repair_respawn_tb3}
after_robot_description_topic=${after_robot_description_topic}
after_joint_states_topic=${after_joint_states_topic}
after_scan_topic=${after_scan_topic}
after_odom_topic=${after_odom_topic}
after_tf_odom_base_footprint=${after_tf_odom_base_footprint}
after_tf_base_footprint_base_link=${after_tf_base_footprint_base_link}
after_tf_map_base=${after_tf_map_base}
repair_tb3_body_tf_and_spawn=${repair_tb3_body_tf_and_spawn}
root_cause=${root_cause}

before_gazebo_node=${before_gazebo_node}
before_spawn_entity_service=${before_spawn_entity_service}
before_tf_static_topic=${before_tf_static_topic}
before_map_topic=${before_map_topic}
before_tf_map_odom=${before_tf_map_odom}
before_clock_topic=${before_clock_topic}
before_cmd_vel_subscriber=${before_cmd_vel_subscriber}
after_gazebo_node=${after_gazebo_node}
after_spawn_entity_service=${after_spawn_entity_service}
after_tf_static_topic=${after_tf_static_topic}
after_map_topic=${after_map_topic}
after_tf_map_odom=${after_tf_map_odom}
after_clock_topic=${after_clock_topic}
after_cmd_vel_subscriber=${after_cmd_vel_subscriber}
EOF

cat "${SUMMARY}"
