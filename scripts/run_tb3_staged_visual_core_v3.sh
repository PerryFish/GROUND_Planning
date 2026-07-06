#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
RUN_ID="$(date +%Y%m%d_%H%M%S)_staged_visual_v3"
RUN_DIR="${ROOT}/test-log/${RUN_ID}"
LATEST="${ROOT}/test-log/latest"
SUMMARY="${LATEST}/tb3_staged_visual_core_v3_summary.md"
REPORT="${ROOT}/reports/T2_staged_visual_core_v3.md"

WORLD="/opt/ros/humble/share/nav2_bringup/worlds/world_only.model"
WAFFLE_MODEL="/opt/ros/humble/share/nav2_bringup/worlds/waffle.model"
NAV2_PARAMS="/opt/ros/humble/share/nav2_bringup/params/nav2_params.yaml"
RSP_LAUNCH="${ROOT}/launch/robot_state_publisher_tb3_waffle_v3.launch.py"
PREVIOUS_BEST_FACTORY_VARIANT="1"
if [ -e "${LATEST}/gazebo_factory_variants_v4_summary.md" ]; then
  PREVIOUS_BEST_FACTORY_VARIANT="$(grep -h '^best_factory_variant=' "${LATEST}/gazebo_factory_variants_v4_summary.md" 2>/dev/null | tail -1 | cut -d= -f2)"
fi
case "${PREVIOUS_BEST_FACTORY_VARIANT}" in
  1|2|3) ;;
  *) PREVIOUS_BEST_FACTORY_VARIANT="1" ;;
esac

mkdir -p "${RUN_DIR}" "${ROOT}/reports"
rm -f "${LATEST}"
ln -s "${RUN_DIR}" "${LATEST}"
mkdir -p "${LATEST}/ros-log" "${LATEST}/ros-home"
mkdir -p "${LATEST}/gazebo-log"

# shellcheck disable=SC1091
source "${ROOT}/scripts/env_ground_explore_host_visual_v2.sh" >"${LATEST}/stage_env.log" 2>&1 || true
export ROS_LOG_DIR="${LATEST}/ros-log"
export ROS_HOME="${LATEST}/ros-home"
export ROS2CLI_NO_DAEMON=1
export GAZEBO_LOG_PATH="${LATEST}/gazebo-log"

node_exists() { timeout 5 ros2 node list 2>/dev/null | grep -Fxq "$1"; }
topic_exists() { timeout 5 ros2 topic list 2>/dev/null | grep -Fxq "$1"; }
service_exists() { timeout 5 ros2 service list 2>/dev/null | grep -Fxq "$1"; }
action_exists() { timeout 5 ros2 action list 2>/dev/null | grep -Fxq "$1"; }
lifecycle_active() { timeout 5 ros2 lifecycle get "$1" 2>/dev/null | grep -qi "active"; }
topic_has_subscriber() { timeout 5 ros2 topic info "$1" -v 2>/dev/null | grep -Eq "Subscription count: [1-9]|Subscribers:"; }
pid_alive() { local pid="$1"; [ -n "${pid}" ] && kill -0 "${pid}" >/dev/null 2>&1; }
tf_ok() {
  local parent="$1"
  local child="$2"
  timeout 6 ros2 run tf2_ros tf2_echo "${parent}" "${child}" >/tmp/ground_explore_t3_tf.$$ 2>&1 &&
    grep -q "Translation:" /tmp/ground_explore_t3_tf.$$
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

write_summary() {
  local staged_visual_core_v3="$1"
  local failed_stage="$2"
  local root_cause="$3"
  cat >"${SUMMARY}" <<EOF
# TB3 Staged Visual Core v3 Summary

Generated: $(date -Is)
run_id=${RUN_ID}

stage_A_gazebo_factory_gui=${stage_A_gazebo_factory_gui}
gazebo_gui_optional=${gazebo_gui_optional}
stage_A_factory_ros=${stage_A_factory_ros}
best_factory_variant=${best_factory_variant}
gzserver_alive=${gzserver_alive}
gzclient_alive=${gzclient_alive}
gazebo_node=${gazebo_node}
spawn_entity_service=${spawn_entity_service}
clock_topic=${clock_topic}
stage_B_robot_state_publisher=${stage_B_robot_state_publisher}
robot_state_publisher=${robot_state_publisher}
robot_description_topic=${robot_description_topic}
tf_static_topic=${tf_static_topic}
tf_base_footprint_base_link=${tf_base_footprint_base_link}
stage_C_spawn_turtlebot3=${stage_C_spawn_turtlebot3}
stage_C_spawn_method=${stage_C_spawn_method}
spawn_success=${spawn_success}
turtlebot_spawned=${turtlebot_spawned}
turtlebot3_diff_drive=${turtlebot3_diff_drive}
turtlebot3_laserscan=${turtlebot3_laserscan}
joint_states_topic=${joint_states_topic}
scan_topic=${scan_topic}
odom_topic=${odom_topic}
cmd_vel_subscriber=${cmd_vel_subscriber}
tf_odom_base_footprint=${tf_odom_base_footprint}
stage_D_slam=${stage_D_slam}
slam_toolbox_node=${slam_toolbox_node}
map_topic=${map_topic}
tf_map_odom=${tf_map_odom}
tf_map_base=${tf_map_base}
stage_E_nav2=${stage_E_nav2}
controller_server_node=${controller_server_node}
planner_server_node=${planner_server_node}
bt_navigator_node=${bt_navigator_node}
nav2_lifecycle_active=${nav2_lifecycle_active}
navigate_to_pose_action=${navigate_to_pose_action}
rviz_robotmodel_should_be_visible=${rviz_robotmodel_should_be_visible}
staged_visual_core_v3=${staged_visual_core_v3}
failed_stage=${failed_stage}
root_cause=${root_cause}
EOF
  cat >"${REPORT}" <<EOF
# T2 Staged Visual Core v3

Generated: $(date -Is)

$(cat "${SUMMARY}")

stage_A_log=${LATEST}/stage_A_gazebo_factory_gui.log
stage_B_log=${LATEST}/stage_B_robot_state_publisher.log
stage_C_log=${LATEST}/stage_C_spawn_turtlebot3.log
stage_D_log=${LATEST}/stage_D_slam.log
stage_E_log=${LATEST}/stage_E_nav2.log
EOF
  cat "${SUMMARY}"
}

stage_A_gazebo_factory_gui=FAIL
gazebo_gui_optional=FAIL
stage_A_factory_ros=FAIL
best_factory_variant="${PREVIOUS_BEST_FACTORY_VARIANT}"
gzserver_alive=FAIL
gzclient_alive=FAIL
gazebo_node=FAIL
spawn_entity_service=FAIL
clock_topic=FAIL
stage_B_robot_state_publisher=FAIL
robot_state_publisher=FAIL
robot_description_topic=FAIL
tf_static_topic=FAIL
tf_base_footprint_base_link=FAIL
stage_C_spawn_turtlebot3=FAIL
stage_C_spawn_method=nav2_waffle_model
spawn_success=FAIL
turtlebot_spawned=FAIL
turtlebot3_diff_drive=FAIL
turtlebot3_laserscan=FAIL
joint_states_topic=FAIL
scan_topic=FAIL
odom_topic=FAIL
cmd_vel_subscriber=FAIL
tf_odom_base_footprint=FAIL
stage_D_slam=FAIL
slam_toolbox_node=FAIL
map_topic=FAIL
tf_map_odom=FAIL
tf_map_base=FAIL
stage_E_nav2=FAIL
controller_server_node=FAIL
planner_server_node=FAIL
bt_navigator_node=FAIL
nav2_lifecycle_active=FAIL
navigate_to_pose_action=FAIL
rviz_robotmodel_should_be_visible=FAIL

pkill -f "tb3_simulation_launch.py" || true
pkill -f "spawn_entity.py" || true
pkill -f "gzserver.*world_only.model" || true
pkill -x "gzclient" || true
sleep 2

# Stage A
if [ "${best_factory_variant}" = "2" ]; then
  gazebo --verbose -s libgazebo_ros_init.so -s libgazebo_ros_factory.so "${WORLD}" \
    >"${LATEST}/stage_A_gazebo_factory_gui.log" 2>&1 &
elif [ "${best_factory_variant}" = "3" ]; then
  ros2 launch gazebo_ros gazebo.launch.py world:="${WORLD}" verbose:=true \
    >"${LATEST}/stage_A_gazebo_factory_gui.log" 2>&1 &
else
  gzserver --verbose -s libgazebo_ros_init.so -s libgazebo_ros_factory.so "${WORLD}" \
    >"${LATEST}/stage_A_gazebo_factory_gui.log" 2>&1 &
  best_factory_variant=1
fi
echo "$!" >"${LATEST}/stage_A_gazebo_factory_gui.pid"
STAGE_A_PID="$!"

wait_until 45 'pgrep -x gzserver >/dev/null 2>&1 && node_exists /gazebo && service_exists /spawn_entity && topic_exists /clock' || true
gzserver_alive="$(pgrep -x gzserver >/dev/null 2>&1 && echo PASS || echo FAIL)"
gazebo_node="$(node_exists /gazebo && echo PASS || echo FAIL)"
spawn_entity_service="$(service_exists /spawn_entity && echo PASS || echo FAIL)"
clock_topic="$(topic_exists /clock && echo PASS || echo FAIL)"
if [ "${gzserver_alive}" = "PASS" ] && [ "${gazebo_node}" = "PASS" ] && [ "${spawn_entity_service}" = "PASS" ] && [ "${clock_topic}" = "PASS" ]; then
  stage_A_factory_ros=PASS
  gzclient --verbose >"${LATEST}/stage_A_gzclient_optional.log" 2>&1 &
  echo "$!" >"${LATEST}/stage_A_gzclient_optional.pid"
  sleep 8
  gzclient_alive="$(pgrep -x gzclient >/dev/null 2>&1 && echo PASS || echo FAIL)"
  gazebo_gui_optional="${gzclient_alive}"
  if [ "${gzclient_alive}" = "PASS" ]; then
    stage_A_gazebo_factory_gui=PASS
  else
    stage_A_gazebo_factory_gui=PASS_HEADLESS_FACTORY
  fi
else
  gzclient_alive="$(pgrep -x gzclient >/dev/null 2>&1 && echo PASS || echo FAIL)"
  gazebo_gui_optional="${gzclient_alive}"
  write_summary FAIL A "Gazebo ROS factory did not provide gzserver, /gazebo node, /spawn_entity service, and /clock."
  exit 0
fi

# Stage B
ros2 launch "${RSP_LAUNCH}" >"${LATEST}/stage_B_robot_state_publisher.log" 2>&1 &
echo "$!" >"${LATEST}/stage_B_robot_state_publisher.pid"
wait_until 30 'node_exists /robot_state_publisher && topic_exists /robot_description && topic_exists /tf_static && tf_ok base_footprint base_link' || true
robot_state_publisher="$(node_exists /robot_state_publisher && echo PASS || echo FAIL)"
robot_description_topic="$(topic_exists /robot_description && echo PASS || echo FAIL)"
tf_static_topic="$(topic_exists /tf_static && echo PASS || echo FAIL)"
tf_base_footprint_base_link="$(tf_ok base_footprint base_link && echo PASS || echo FAIL)"
if [ "${robot_state_publisher}" = "PASS" ] && [ "${robot_description_topic}" = "PASS" ] && [ "${tf_static_topic}" = "PASS" ] && [ "${tf_base_footprint_base_link}" = "PASS" ]; then
  stage_B_robot_state_publisher=PASS
else
  write_summary FAIL B "robot_state_publisher did not provide robot_description, tf_static, and base_footprint to base_link."
  exit 0
fi

# Stage C
timeout 60 ros2 run gazebo_ros spawn_entity.py -entity turtlebot3_waffle -file "${WAFFLE_MODEL}" -x -2.0 -y -0.5 -z 0.01 -Y 0.0 \
  >"${LATEST}/stage_C_spawn_turtlebot3.log" 2>&1 || true
wait_until 60 'topic_exists /scan && topic_exists /odom && topic_exists /joint_states && topic_exists /tf && tf_ok odom base_footprint && topic_has_subscriber /cmd_vel' || true
turtlebot3_diff_drive="$(node_exists /turtlebot3_diff_drive && echo PASS || echo FAIL)"
turtlebot3_laserscan="$(node_exists /turtlebot3_laserscan && echo PASS || echo FAIL)"
joint_states_topic="$(topic_exists /joint_states && echo PASS || echo FAIL)"
scan_topic="$(topic_exists /scan && echo PASS || echo FAIL)"
odom_topic="$(topic_exists /odom && echo PASS || echo FAIL)"
cmd_vel_subscriber="$(topic_has_subscriber /cmd_vel && echo PASS || echo FAIL)"
tf_odom_base_footprint="$(tf_ok odom base_footprint && echo PASS || echo FAIL)"
if grep -q "Successfully spawned entity" "${LATEST}/stage_C_spawn_turtlebot3.log" 2>/dev/null || { [ "${scan_topic}" = "PASS" ] && [ "${odom_topic}" = "PASS" ]; }; then
  turtlebot_spawned=PASS
  spawn_success=PASS
fi
if [ "${turtlebot_spawned}" = "PASS" ] && [ "${scan_topic}" = "PASS" ] && [ "${odom_topic}" = "PASS" ] && [ "${joint_states_topic}" = "PASS" ] && [ "${tf_odom_base_footprint}" = "PASS" ]; then
  stage_C_spawn_turtlebot3=PASS
else
  write_summary FAIL C "TurtleBot3 spawn did not produce /scan, /odom, /joint_states, and odom to base_footprint TF."
  exit 0
fi

# Stage D
ros2 launch nav2_bringup slam_launch.py use_sim_time:=True params_file:="${NAV2_PARAMS}" \
  >"${LATEST}/stage_D_slam.log" 2>&1 &
echo "$!" >"${LATEST}/stage_D_slam.pid"
wait_until 90 'node_exists /slam_toolbox && topic_exists /map && tf_ok map odom' || true
slam_toolbox_node="$(node_exists /slam_toolbox && echo PASS || echo FAIL)"
map_topic="$(topic_exists /map && echo PASS || echo FAIL)"
tf_map_odom="$(tf_ok map odom && echo PASS || echo FAIL)"
tf_map_base="$(tf_ok map base_footprint && echo PASS || echo FAIL)"
if [ "${slam_toolbox_node}" = "PASS" ] && [ "${map_topic}" = "PASS" ] && [ "${tf_map_odom}" = "PASS" ]; then
  stage_D_slam=PASS
else
  write_summary FAIL D "SLAM did not provide /map and map to odom TF."
  exit 0
fi

# Stage E
if ! (topic_exists /scan && topic_exists /odom && topic_exists /tf && tf_ok odom base_footprint && tf_ok map odom && tf_ok map base_footprint && topic_exists /map); then
  write_summary FAIL E "Nav2 preflight failed: scan/odom/tf/map or map/odom/base TF missing."
  exit 0
fi
ros2 launch nav2_bringup navigation_launch.py use_sim_time:=True autostart:=True params_file:="${NAV2_PARAMS}" use_composition:=False \
  >"${LATEST}/stage_E_nav2.log" 2>&1 &
echo "$!" >"${LATEST}/stage_E_nav2.pid"
wait_until 120 'node_exists /controller_server && node_exists /planner_server && node_exists /bt_navigator && lifecycle_active /controller_server && lifecycle_active /planner_server && lifecycle_active /bt_navigator && action_exists /navigate_to_pose' || true
controller_server_node="$(node_exists /controller_server && echo PASS || echo FAIL)"
planner_server_node="$(node_exists /planner_server && echo PASS || echo FAIL)"
bt_navigator_node="$(node_exists /bt_navigator && echo PASS || echo FAIL)"
nav2_lifecycle_active=FAIL
if lifecycle_active /controller_server && lifecycle_active /planner_server && lifecycle_active /bt_navigator; then
  nav2_lifecycle_active=PASS
fi
navigate_to_pose_action="$(action_exists /navigate_to_pose && echo PASS || echo FAIL)"
if [ "${controller_server_node}" = "PASS" ] && [ "${planner_server_node}" = "PASS" ] && [ "${bt_navigator_node}" = "PASS" ] && [ "${nav2_lifecycle_active}" = "PASS" ] && [ "${navigate_to_pose_action}" = "PASS" ]; then
  stage_E_nav2=PASS
fi

if [ "${robot_description_topic}" = "PASS" ] && [ "${joint_states_topic}" = "PASS" ] && [ "${tf_map_base}" = "PASS" ]; then
  rviz_robotmodel_should_be_visible=PASS
fi

if [ "${stage_E_nav2}" = "PASS" ]; then
  write_summary PASS NONE "Staged Gazebo, RSP, spawn, SLAM, and Nav2 are ready."
else
  write_summary PARTIAL E "Gazebo/TB3/SLAM are ready, but Nav2 lifecycle or navigate_to_pose is incomplete."
fi
