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
  RUN_ID="$(date +%Y%m%d_%H%M%S)_host_ros_graph_snapshot_final"
  RUN_DIR="${ROOT}/test-log/${RUN_ID}"
  mkdir -p "${RUN_DIR}"
  ln -s "${RUN_DIR}" "${LATEST}"
fi
OUT="${LATEST}/host_ros_graph_snapshot_final.md"
TMP_DIR="${LATEST}/snapshot_tmp"
mkdir -p "${TMP_DIR}"

# shellcheck disable=SC1091
source "${ROOT}/scripts/env_ground_explore_host_final.sh" >"${TMP_DIR}/snapshot_env.log" 2>&1 || true

node_exists() { timeout 5 ros2 node list 2>/dev/null | grep -Fxq "$1"; }
topic_exists() { timeout 5 ros2 topic list 2>/dev/null | grep -Fxq "$1"; }
service_exists() { timeout 5 ros2 service list 2>/dev/null | grep -Fxq "$1"; }
action_exists() { timeout 5 ros2 action list 2>/dev/null | grep -Fxq "$1"; }
lifecycle_active() { timeout 5 ros2 lifecycle get "$1" 2>/dev/null | grep -qi "active"; }
topic_has_subscriber() { timeout 5 ros2 topic info "$1" -v 2>/dev/null | grep -Eq "Subscription count: [1-9]|Subscribers: [1-9]"; }
tf_ok() {
  local parent="$1"
  local child="$2"
  local log="${TMP_DIR}/tf_${parent}_${child}.log"
  timeout 6 ros2 run tf2_ros tf2_echo "${parent}" "${child}" >"${log}" 2>&1 &&
    grep -q "Translation:" "${log}"
}

gzserver_alive="$(pgrep -x gzserver >/dev/null 2>&1 && echo PASS || echo FAIL)"
gzclient_alive="$(pgrep -x gzclient >/dev/null 2>&1 && echo PASS || echo FAIL)"
rviz_alive="$(pgrep -x rviz2 >/dev/null 2>&1 && echo PASS || echo FAIL)"
gazebo_node="$(node_exists /gazebo && echo PASS || echo FAIL)"
spawn_entity_service="$(service_exists /spawn_entity && echo PASS || echo FAIL)"
delete_entity_service="$(service_exists /delete_entity && echo PASS || echo FAIL)"
robot_description_topic="$(topic_exists /robot_description && echo PASS || echo FAIL)"
joint_states_topic="$(topic_exists /joint_states && echo PASS || echo FAIL)"
scan_topic="$(topic_exists /scan && echo PASS || echo FAIL)"
odom_topic="$(topic_exists /odom && echo PASS || echo FAIL)"
tf_topic="$(topic_exists /tf && echo PASS || echo FAIL)"
tf_static_topic="$(topic_exists /tf_static && echo PASS || echo FAIL)"
map_topic="$(topic_exists /map && echo PASS || echo FAIL)"
map_metadata_topic="$(topic_exists /map_metadata && echo PASS || echo FAIL)"
clock_topic="$(topic_exists /clock && echo PASS || echo FAIL)"
cmd_vel_subscriber="$(topic_has_subscriber /cmd_vel && echo PASS || echo FAIL)"
tf_odom_base_footprint="$(tf_ok odom base_footprint && echo PASS || echo FAIL)"
tf_base_footprint_base_link="$(tf_ok base_footprint base_link && echo PASS || echo FAIL)"
tf_map_odom="$(tf_ok map odom && echo PASS || echo FAIL)"
tf_map_base="$(tf_ok map base_footprint && echo PASS || echo FAIL)"
navigate_to_pose_action="$(action_exists /navigate_to_pose && echo PASS || echo FAIL)"
nav2_lifecycle_active=FAIL
if lifecycle_active /controller_server && lifecycle_active /planner_server && lifecycle_active /bt_navigator; then
  nav2_lifecycle_active=PASS
fi
behavior_server_lifecycle="$(lifecycle_active /behavior_server && echo PASS || echo FAIL)"
waypoint_follower_lifecycle="$(lifecycle_active /waypoint_follower && echo PASS || echo FAIL)"
explore_node=FAIL
if node_exists /explore_node || node_exists /explore; then
  explore_node=PASS
fi
frontier_topic=FAIL
timeout 5 ros2 topic list 2>/dev/null | grep -Eq "frontier|explore" && frontier_topic=PASS
turtlebot_spawned_by_topics=FAIL
if [ "${scan_topic}" = "PASS" ] && [ "${odom_topic}" = "PASS" ] && [ "${joint_states_topic}" = "PASS" ]; then
  turtlebot_spawned_by_topics=PASS
fi
host_ros_graph_ready_for_manual_goal=FAIL
if [ "${scan_topic}" = "PASS" ] && [ "${odom_topic}" = "PASS" ] && [ "${tf_map_base}" = "PASS" ] && [ "${nav2_lifecycle_active}" = "PASS" ] && [ "${navigate_to_pose_action}" = "PASS" ]; then
  host_ros_graph_ready_for_manual_goal=PASS
fi
host_ros_graph_ready_for_explore=FAIL
if [ "${host_ros_graph_ready_for_manual_goal}" = "PASS" ] && [ "${map_topic}" = "PASS" ]; then
  host_ros_graph_ready_for_explore=PASS
fi

root_cause="ROS graph is ready for manual goal."
if [ "${gzserver_alive}" = "FAIL" ]; then
  root_cause="gzserver is not running."
elif [ "${spawn_entity_service}" = "FAIL" ] && [ "${turtlebot_spawned_by_topics}" = "FAIL" ]; then
  root_cause="Gazebo factory/spawn is not visible and TurtleBot3 topics are missing."
elif [ "${scan_topic}" = "FAIL" ] || [ "${odom_topic}" = "FAIL" ]; then
  root_cause="TurtleBot3 did not publish required scan/odom topics."
elif [ "${tf_map_base}" = "FAIL" ]; then
  root_cause="TF map to base is not connected."
elif [ "${nav2_lifecycle_active}" = "FAIL" ]; then
  root_cause="Nav2 lifecycle is not active."
elif [ "${navigate_to_pose_action}" = "FAIL" ]; then
  root_cause="NavigateToPose action is not available."
fi

{
  echo "# Host ROS Graph Snapshot Final"
  echo
  echo "Generated: $(date -Is)"
  echo
  echo "## Summary"
  echo
  echo "gzserver_alive=${gzserver_alive}"
  echo "gzclient_alive=${gzclient_alive}"
  echo "rviz_alive=${rviz_alive}"
  echo "gazebo_node=${gazebo_node}"
  echo "spawn_entity_service=${spawn_entity_service}"
  echo "delete_entity_service=${delete_entity_service}"
  echo "turtlebot_spawned_by_topics=${turtlebot_spawned_by_topics}"
  echo "robot_description_topic=${robot_description_topic}"
  echo "joint_states_topic=${joint_states_topic}"
  echo "scan_topic=${scan_topic}"
  echo "odom_topic=${odom_topic}"
  echo "tf_topic=${tf_topic}"
  echo "tf_static_topic=${tf_static_topic}"
  echo "map_topic=${map_topic}"
  echo "map_metadata_topic=${map_metadata_topic}"
  echo "clock_topic=${clock_topic}"
  echo "cmd_vel_subscriber=${cmd_vel_subscriber}"
  echo "tf_odom_base_footprint=${tf_odom_base_footprint}"
  echo "tf_base_footprint_base_link=${tf_base_footprint_base_link}"
  echo "tf_map_odom=${tf_map_odom}"
  echo "tf_map_base=${tf_map_base}"
  echo "nav2_lifecycle_active=${nav2_lifecycle_active}"
  echo "behavior_server_lifecycle=${behavior_server_lifecycle}"
  echo "waypoint_follower_lifecycle=${waypoint_follower_lifecycle}"
  echo "navigate_to_pose_action=${navigate_to_pose_action}"
  echo "explore_node=${explore_node}"
  echo "frontier_topic=${frontier_topic}"
  echo "host_ros_graph_ready_for_manual_goal=${host_ros_graph_ready_for_manual_goal}"
  echo "host_ros_graph_ready_for_explore=${host_ros_graph_ready_for_explore}"
  echo "root_cause=${root_cause}"
  echo
  echo "## Processes"
  pgrep -af "gzserver|gzclient|rviz2|tb3_simulation_launch.py|spawn_entity.py|robot_state_publisher|slam_toolbox|nav2_container|controller_server|planner_server|bt_navigator|explore" || true
  echo
  echo "## Nodes"
  timeout 8 ros2 node list || true
  echo
  echo "## Topics"
  timeout 8 ros2 topic list || true
  echo
  echo "## Services"
  timeout 8 ros2 service list || true
  echo
  echo "## Actions"
  timeout 8 ros2 action list || true
  echo
  echo "## Key Topic Info"
  for topic in /robot_description /joint_states /scan /odom /tf /tf_static /map /map_metadata /cmd_vel /cmd_vel_nav /clock; do
    echo "### ${topic}"
    timeout 5 ros2 topic info "${topic}" -v || true
  done
  echo
  echo "## NavigateToPose Action Info"
  timeout 5 ros2 action info /navigate_to_pose || true
  echo
  echo "## Lifecycle"
  timeout 5 ros2 lifecycle get /controller_server || true
  timeout 5 ros2 lifecycle get /planner_server || true
  timeout 5 ros2 lifecycle get /bt_navigator || true
  timeout 5 ros2 lifecycle get /behavior_server || true
  timeout 5 ros2 lifecycle get /waypoint_follower || true
  echo
  echo "## TF Logs"
  for f in "${TMP_DIR}"/tf_*.log; do
    [ -r "${f}" ] || continue
    echo "### $(basename "${f}")"
    tail -40 "${f}" || true
  done
} >"${OUT}"

cat "${OUT}"
