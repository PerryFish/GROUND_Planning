#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LATEST="${ROOT}/test-log/latest"
if [ -n "${GROUND_EXPLORE_RUN_DIR:-}" ]; then
  RUN_DIR="${GROUND_EXPLORE_RUN_DIR}"
else
  RUN_DIR="${ROOT}/test-log/$(date +%Y%m%d_%H%M%S)_center_spawn_core_v3"
fi
mkdir -p "${RUN_DIR}/logs" "${RUN_DIR}/summaries" "${RUN_DIR}/ros-log" "${ROOT}/reports"
rm -f "${LATEST}"
ln -s "${RUN_DIR}" "${LATEST}"
SUMMARY="${RUN_DIR}/center_spawn_core_v3_summary.md"

# shellcheck disable=SC1091
source "${ROOT}/scripts/env_ground_explore_host_final.sh" >"${RUN_DIR}/logs/center_spawn_env.log" 2>&1 || true
export HOME="/home/nuaa"
export ROS_LOG_DIR="${RUN_DIR}/ros-log"

ROBOT_X="${GROUND_EXPLORE_ROBOT_X:-1.0}"
ROBOT_Y="${GROUND_EXPLORE_ROBOT_Y:-1.0}"
ROBOT_Z="${GROUND_EXPLORE_ROBOT_Z:-0.01}"
ROBOT_YAW="${GROUND_EXPLORE_ROBOT_YAW:-0.0}"
WORLD="/opt/ros/humble/share/nav2_bringup/worlds/world_only.model"
WAFFLE_MODEL="/opt/ros/humble/share/nav2_bringup/worlds/waffle.model"
RSP_LAUNCH="${ROOT}/launch/robot_state_publisher_tb3_waffle_v3.launch.py"
NAV2_PARAMS="/opt/ros/humble/share/nav2_bringup/params/nav2_params.yaml"

node_exists() { timeout 5 ros2 node list 2>/dev/null | grep -Fxq "$1"; }
topic_exists() { timeout 5 ros2 topic list 2>/dev/null | grep -Fxq "$1"; }
service_exists() { timeout 5 ros2 service list 2>/dev/null | grep -Fxq "$1"; }
action_exists() { timeout 5 ros2 action list 2>/dev/null | grep -Fxq "$1"; }
lifecycle_active() { timeout 5 ros2 lifecycle get "$1" 2>/dev/null | grep -qi "active"; }
topic_has_subscriber() { timeout 5 ros2 topic info "$1" -v 2>/dev/null | grep -Eq "Subscription count: [1-9]|Subscribers: [1-9]"; }
tf_ok() {
  local parent="$1" child="$2" log="${RUN_DIR}/logs/tf_${parent}_${child}.log"
  timeout 8 ros2 run tf2_ros tf2_echo "${parent}" "${child}" >"${log}" 2>&1 && grep -q "Translation:" "${log}"
}
wait_until() {
  local max_seconds="$1" cmd="$2" waited=0
  while [ "${waited}" -lt "${max_seconds}" ]; do
    if eval "${cmd}"; then return 0; fi
    sleep 5
    waited=$((waited + 5))
  done
  return 1
}
write_summary() {
  local result="$1" cause="$2"
  cat >"${SUMMARY}" <<EOF
# Center Spawn Core V3 Summary

Generated: $(date -Is)
run_dir=${RUN_DIR}
robot_spawn_x=${ROBOT_X}
robot_spawn_y=${ROBOT_Y}
robot_spawn_z=${ROBOT_Z}
robot_spawn_yaw=${ROBOT_YAW}
gazebo_factory=${gazebo_factory}
spawn_entity_service=${spawn_entity_service}
robot_state_publisher=${robot_state_publisher}
robot_description_topic=${robot_description_topic}
spawn_success=${spawn_success}
scan_topic=${scan_topic}
odom_topic=${odom_topic}
joint_states_topic=${joint_states_topic}
cmd_vel_subscriber=${cmd_vel_subscriber}
tf_odom_base_footprint=${tf_odom_base_footprint}
tf_base_footprint_base_link=${tf_base_footprint_base_link}
slam_started=${slam_started}
map_topic=${map_topic}
tf_map_odom=${tf_map_odom}
tf_map_base=${tf_map_base}
nav2_started=${nav2_started}
nav2_lifecycle_active=${nav2_lifecycle_active}
navigate_to_pose_action=${navigate_to_pose_action}
global_costmap_topic=${global_costmap_topic}
local_costmap_topic=${local_costmap_topic}
costmap_out_of_bounds=${costmap_out_of_bounds}
center_spawn_core_v3=${result}
root_cause=${cause}
EOF
  cat "${SUMMARY}"
}

gazebo_factory=FAIL
spawn_entity_service=FAIL
robot_state_publisher=FAIL
robot_description_topic=FAIL
spawn_success=FAIL
scan_topic=FAIL
odom_topic=FAIL
joint_states_topic=FAIL
cmd_vel_subscriber=FAIL
tf_odom_base_footprint=FAIL
tf_base_footprint_base_link=FAIL
slam_started=FAIL
map_topic=FAIL
tf_map_odom=FAIL
tf_map_base=FAIL
nav2_started=FAIL
nav2_lifecycle_active=FAIL
navigate_to_pose_action=FAIL
global_costmap_topic=FAIL
local_costmap_topic=FAIL
costmap_out_of_bounds=NO

GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/stop_ground_explore_host_processes.sh" >"${RUN_DIR}/logs/center_spawn_stop.log" 2>&1 || true
if ss -ltnp 2>/dev/null | grep -q ':11345'; then
  costmap_out_of_bounds=NO
  write_summary FAIL "Gazebo master port 11345 is still occupied before Stage A."
  exit 0
fi

gzserver --verbose -s libgazebo_ros_init.so -s libgazebo_ros_factory.so "${WORLD}" >"${RUN_DIR}/logs/stage_A_gzserver.log" 2>&1 &
echo "$!" >"${RUN_DIR}/stage_A_gzserver.pid"
gzclient --verbose >"${RUN_DIR}/logs/stage_A_gzclient_optional.log" 2>&1 &
echo "$!" >"${RUN_DIR}/stage_A_gzclient.pid"
wait_until 70 'node_exists /gazebo && service_exists /spawn_entity && topic_exists /clock' || true
spawn_entity_service="$(service_exists /spawn_entity && echo PASS || echo FAIL)"
if node_exists /gazebo && [ "${spawn_entity_service}" = "PASS" ] && topic_exists /clock; then gazebo_factory=PASS; fi
[ "${gazebo_factory}" = "PASS" ] || { write_summary FAIL "Gazebo factory did not expose /gazebo, /spawn_entity, and /clock."; exit 0; }

ros2 launch "${RSP_LAUNCH}" >"${RUN_DIR}/logs/stage_B_robot_state_publisher.log" 2>&1 &
echo "$!" >"${RUN_DIR}/stage_B_robot_state_publisher.pid"
wait_until 45 'node_exists /robot_state_publisher && topic_exists /robot_description && topic_exists /tf_static && tf_ok base_footprint base_link && tf_ok base_link base_scan' || true
robot_description_topic="$(topic_exists /robot_description && echo PASS || echo FAIL)"
if node_exists /robot_state_publisher && [ "${robot_description_topic}" = "PASS" ] && tf_ok base_footprint base_link; then robot_state_publisher=PASS; fi
[ "${robot_state_publisher}" = "PASS" ] || { write_summary FAIL "robot_state_publisher did not publish robot_description and fixed base TF."; exit 0; }

if service_exists /delete_entity; then
  timeout 15 ros2 service call /delete_entity gazebo_msgs/srv/DeleteEntity "{name: 'turtlebot3_waffle'}" >"${RUN_DIR}/logs/stage_C_delete_entity.log" 2>&1 || true
  sleep 2
fi
timeout 70 ros2 run gazebo_ros spawn_entity.py -entity turtlebot3_waffle -file "${WAFFLE_MODEL}" -x "${ROBOT_X}" -y "${ROBOT_Y}" -z "${ROBOT_Z}" -Y "${ROBOT_YAW}" >"${RUN_DIR}/logs/stage_C_spawn_entity.log" 2>&1 || true
grep -q "Successfully spawned entity" "${RUN_DIR}/logs/stage_C_spawn_entity.log" 2>/dev/null && spawn_success=PASS
wait_until 90 'topic_exists /scan && topic_exists /odom && topic_exists /joint_states && topic_exists /tf && topic_exists /tf_static && topic_has_subscriber /cmd_vel && tf_ok odom base_footprint && tf_ok base_footprint base_link' || true
scan_topic="$(topic_exists /scan && echo PASS || echo FAIL)"
odom_topic="$(topic_exists /odom && echo PASS || echo FAIL)"
joint_states_topic="$(topic_exists /joint_states && echo PASS || echo FAIL)"
cmd_vel_subscriber="$(topic_has_subscriber /cmd_vel && echo PASS || echo FAIL)"
tf_odom_base_footprint="$(tf_ok odom base_footprint && echo PASS || echo FAIL)"
tf_base_footprint_base_link="$(tf_ok base_footprint base_link && echo PASS || echo FAIL)"
[ "${spawn_success}" = "PASS" ] && [ "${scan_topic}" = "PASS" ] && [ "${odom_topic}" = "PASS" ] && [ "${tf_odom_base_footprint}" = "PASS" ] || { write_summary FAIL "Center spawn did not produce scan, odom, and odom->base TF."; exit 0; }

ros2 launch nav2_bringup slam_launch.py use_sim_time:=True >"${RUN_DIR}/logs/stage_D_slam.log" 2>&1 &
echo "$!" >"${RUN_DIR}/stage_D_slam.pid"
wait_until 120 'node_exists /slam_toolbox && topic_exists /map && topic_exists /map_metadata && tf_ok map odom && tf_ok map base_footprint' || true
map_topic="$(topic_exists /map && echo PASS || echo FAIL)"
tf_map_odom="$(tf_ok map odom && echo PASS || echo FAIL)"
tf_map_base="$(tf_ok map base_footprint && echo PASS || echo FAIL)"
if node_exists /slam_toolbox && [ "${map_topic}" = "PASS" ] && [ "${tf_map_base}" = "PASS" ]; then slam_started=PASS; fi
[ "${slam_started}" = "PASS" ] || { write_summary FAIL "SLAM did not provide /map and map->base TF after center spawn."; exit 0; }

ros2 launch nav2_bringup navigation_launch.py use_sim_time:=True autostart:=True params_file:="${NAV2_PARAMS}" use_composition:=False >"${RUN_DIR}/logs/stage_E_nav2.log" 2>&1 &
echo "$!" >"${RUN_DIR}/stage_E_nav2.pid"
nav2_started=PASS
wait_until 150 'node_exists /controller_server && node_exists /planner_server && node_exists /bt_navigator && lifecycle_active /controller_server && lifecycle_active /planner_server && lifecycle_active /bt_navigator && action_exists /navigate_to_pose && topic_exists /global_costmap/costmap && topic_exists /local_costmap/costmap' || true
if lifecycle_active /controller_server && lifecycle_active /planner_server && lifecycle_active /bt_navigator; then nav2_lifecycle_active=PASS; fi
navigate_to_pose_action="$(action_exists /navigate_to_pose && echo PASS || echo FAIL)"
global_costmap_topic="$(topic_exists /global_costmap/costmap && echo PASS || echo FAIL)"
local_costmap_topic="$(topic_exists /local_costmap/costmap && echo PASS || echo FAIL)"
sleep 10
if rg -qi "Robot is out of bounds of the costmap|Sensor origin .*out of map bounds" "${RUN_DIR}/logs/stage_E_nav2.log" "${RUN_DIR}/ros-log" 2>/dev/null; then
  costmap_out_of_bounds=YES
fi

if [ "${nav2_lifecycle_active}" = "PASS" ] && [ "${navigate_to_pose_action}" = "PASS" ] && [ "${costmap_out_of_bounds}" = "NO" ]; then
  write_summary PASS "Center-spawn Gazebo, TB3, SLAM, and Nav2 are ready."
elif [ "${nav2_lifecycle_active}" = "PASS" ] && [ "${navigate_to_pose_action}" = "PASS" ]; then
  write_summary PARTIAL "Nav2 is active, but costmap out-of-bounds warnings remain."
else
  write_summary FAIL "Nav2 did not become active or NavigateToPose is missing."
fi
