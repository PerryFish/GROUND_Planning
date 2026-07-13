#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LOG_DIR="${ROOT}/test-log/latest"
OUT="${LOG_DIR}/planning_chain_diagnosis.md"

mkdir -p "${LOG_DIR}"
# shellcheck disable=SC1091
source "${ROOT}/scripts/env_ground_explore.sh" >/dev/null 2>&1 || true

run_block() {
  local title="$1"
  shift
  {
    echo
    echo "## ${title}"
    echo
    echo '```text'
    timeout 15 "$@" 2>&1 || true
    echo '```'
  } >>"${OUT}"
}

proc_find() {
  local pattern="$1"
  ps -eo pid=,args= | grep -E "${pattern}" | grep -v grep | grep -v bwrap | grep -v codex-linux-sandbox | grep -v "diagnose_planning_chain" || true
}

proc_alive() {
  [ -n "$(proc_find "$1")" ]
}

ros2_list_nodes() { timeout 10 ros2 node list --no-daemon 2>&1 || timeout 10 ros2 node list 2>&1 || true; }
ros2_list_topics() { timeout 10 ros2 topic list --no-daemon 2>&1 || timeout 10 ros2 topic list 2>&1 || true; }
ros2_list_actions() { timeout 10 ros2 action list 2>&1 || true; }
ros2_list_services() { timeout 10 ros2 service list 2>&1 || true; }

topic_exists() { printf '%s\n' "${TOPICS}" | grep -Fxq "$1"; }
action_exists() { printf '%s\n' "${ACTIONS}" | grep -Fxq "$1"; }
node_exists() { printf '%s\n' "${NODES}" | grep -Fxq "$1"; }

sample_once() {
  local topic="$1"
  {
    echo
    echo "### ${topic}"
    echo '```text'
    if topic_exists "${topic}"; then
      timeout 5 ros2 topic echo "${topic}" --once 2>&1 || true
    else
      echo "topic_missing"
    fi
    echo '```'
  } >>"${OUT}"
}

param_get() {
  local node="$1"
  local param="$2"
  timeout 5 ros2 param get "${node}" "${param}" 2>&1 || true
}

lifecycle_get() {
  local node="$1"
  if node_exists "${node}"; then
    timeout 5 ros2 lifecycle get "${node}" 2>&1 || true
  else
    echo "node_missing"
  fi
}

status_from_topic() {
  topic_exists "$1" && echo PASS || echo FAIL
}

status_from_action() {
  action_exists "$1" && echo PASS || echo FAIL
}

{
  echo "# Ground Explore V4 Planning Chain Diagnosis"
  echo
  echo "Generated: $(date -Iseconds)"
  echo
  echo "## Core Process Check"
  echo
  echo '```text'
  echo "[gazebo]"
  proc_find "gazebo|gzserver|gzclient"
  echo "[slam_toolbox]"
  proc_find "slam_toolbox"
  echo "[controller_server]"
  proc_find "controller_server"
  echo '```'
} >"${OUT}"

NODES="$(ros2_list_nodes)"
TOPICS="$(ros2_list_topics)"
ACTIONS="$(ros2_list_actions)"
SERVICES="$(ros2_list_services)"

gazebo_node="$(node_exists /gazebo && echo PASS || echo FAIL)"
slam_toolbox_node="$(node_exists /slam_toolbox && echo PASS || echo FAIL)"
controller_server_node="$(node_exists /controller_server && echo PASS || echo FAIL)"
planner_server_node="$(node_exists /planner_server && echo PASS || echo FAIL)"
bt_navigator_node="$(node_exists /bt_navigator && echo PASS || echo FAIL)"
scan_topic="$(topic_exists /scan && echo PASS || echo FAIL)"
odom_topic="$(topic_exists /odom && echo PASS || echo FAIL)"
tf_topic="$(topic_exists /tf && echo PASS || echo FAIL)"
map_topic="$(topic_exists /map && echo PASS || echo FAIL)"
navigate_to_pose_action="$(action_exists /navigate_to_pose && echo PASS || echo FAIL)"
nav2_managed_nodes_active="PASS"
for n in /controller_server /planner_server /behavior_server /bt_navigator /waypoint_follower; do
  if ! timeout 5 ros2 lifecycle get "${n}" 2>&1 | grep -Eiq "active"; then
    nav2_managed_nodes_active="FAIL"
  fi
done

core_runtime_ready="FAIL"
if [ "${gazebo_node}" = "PASS" ] && [ "${slam_toolbox_node}" = "PASS" ] && \
   [ "${controller_server_node}" = "PASS" ] && [ "${planner_server_node}" = "PASS" ] && \
   [ "${bt_navigator_node}" = "PASS" ] && [ "${scan_topic}" = "PASS" ] && \
   [ "${odom_topic}" = "PASS" ] && [ "${tf_topic}" = "PASS" ] && [ "${map_topic}" = "PASS" ] && \
   [ "${navigate_to_pose_action}" = "PASS" ] && [ "${nav2_managed_nodes_active}" = "PASS" ]; then
  core_runtime_ready="PASS"
fi
core_processes_alive="${core_runtime_ready}"

{
  echo
  echo "core_runtime_ready=${core_runtime_ready}"
  echo "core_processes_alive=${core_processes_alive}"
  echo "gazebo_node=${gazebo_node}"
  echo "slam_toolbox_node=${slam_toolbox_node}"
  echo "controller_server_node=${controller_server_node}"
  echo "planner_server_node=${planner_server_node}"
  echo "bt_navigator_node=${bt_navigator_node}"
  echo "scan_topic=${scan_topic}"
  echo "odom_topic=${odom_topic}"
  echo "tf_topic=${tf_topic}"
  echo "map_topic=${map_topic}"
  echo "navigate_to_pose_action=${navigate_to_pose_action}"
  echo "nav2_managed_nodes_active=${nav2_managed_nodes_active}"
  if [ "${core_runtime_ready}" = "FAIL" ]; then
    echo
    echo "Core runtime check failed; live ROS graph diagnosis may be incomplete."
  fi
  echo
  echo "## ROS Graph"
  echo
  echo "### Nodes"
  echo '```text'
  printf '%s\n' "${NODES}"
  echo '```'
  echo
  echo "### Topics"
  echo '```text'
  printf '%s\n' "${TOPICS}"
  echo '```'
  echo
  echo "### Actions"
  echo '```text'
  printf '%s\n' "${ACTIONS}"
  echo '```'
  echo
  echo "### Services"
  echo '```text'
  printf '%s\n' "${SERVICES}"
  echo '```'
  echo
  echo "## Fuzzy Topic Search"
  echo '```text'
  printf '%s\n' "${TOPICS}" | grep -Ei "map|scan|odom|tf|cmd_vel|costmap|plan|frontier|explore|marker|goal" || true
  echo '```'
  echo
  echo "## Fuzzy Action Search"
  echo '```text'
  printf '%s\n' "${ACTIONS}" | grep -Ei "navigate|pose|path|follow" || true
  echo '```'
} >>"${OUT}"

{
  echo
  echo "## Nav2 Lifecycle"
  for n in /controller_server /planner_server /behavior_server /bt_navigator /waypoint_follower /lifecycle_manager_navigation /map_saver; do
    echo
    echo "### ${n}"
    echo '```text'
    lifecycle_get "${n}"
    echo '```'
  done
} >>"${OUT}"

explore_node="$(printf '%s\n' "${NODES}" | grep -Ei '^/.*explore' | head -1 || true)"

{
  echo
  echo "## use_sim_time"
  for n in /controller_server /planner_server /bt_navigator /slam_toolbox "${explore_node:-/explore}"; do
    [ -n "${n}" ] || continue
    echo
    echo "### ${n}"
    echo '```text'
    param_get "${n}" use_sim_time
    echo '```'
  done
} >>"${OUT}"

use_sim_time_consistent="PASS"
for n in /controller_server /planner_server /bt_navigator /slam_toolbox; do
  if node_exists "${n}"; then
    if ! param_get "${n}" use_sim_time | grep -Eiq "true"; then
      use_sim_time_consistent="FAIL"
    fi
  else
    use_sim_time_consistent="FAIL"
  fi
done
if [ -n "${explore_node}" ]; then
  if ! param_get "${explore_node}" use_sim_time | grep -Eiq "true"; then
    use_sim_time_consistent="FAIL"
  fi
else
  use_sim_time_consistent="FAIL"
fi

{
  echo
  echo "## Node Info"
  echo
  echo "### Explore Nodes"
  echo '```text'
  printf '%s\n' "${NODES}" | grep -Ei "explore" || true
  echo '```'
  for n in "${explore_node}" /controller_server /planner_server /bt_navigator; do
    [ -n "${n}" ] || continue
    echo
    echo "### node info ${n}"
    echo '```text'
    if node_exists "${n}"; then
      timeout 10 ros2 node info "${n}" 2>&1 || true
    else
      echo "node_missing"
    fi
    echo '```'
  done
} >>"${OUT}"

explore_costmap_topic_match="FAIL"
explore_action_name_match="FAIL"
robot_base_frame_match="FAIL"
high_risk_mismatch="YES"
high_risk_frame_mismatch="YES"

if [ -n "${explore_node}" ]; then
  explore_info="$(timeout 10 ros2 node info "${explore_node}" 2>&1 || true)"
  if printf '%s\n' "${explore_info}" | grep -Eq "/global_costmap/costmap|/local_costmap/costmap|costmap"; then
    if topic_exists /global_costmap/costmap || topic_exists /local_costmap/costmap; then
      explore_costmap_topic_match="PASS"
    fi
  fi
  if printf '%s\n' "${explore_info}" | grep -Eq "/navigate_to_pose|NavigateToPose"; then
    if action_exists /navigate_to_pose; then
      explore_action_name_match="PASS"
    fi
  fi
  base_param="$(param_get "${explore_node}" robot_base_frame)"
  global_param="$(param_get "${explore_node}" global_frame)"
  costmap_param="$(param_get "${explore_node}" costmap_topic)"
  {
    echo
    echo "## Explore Parameter Check"
    echo '```text'
    echo "explore_node=${explore_node}"
    echo "robot_base_frame=${base_param}"
    echo "global_frame=${global_param}"
    echo "costmap_topic=${costmap_param}"
    echo '```'
  } >>"${OUT}"
  if printf '%s\n' "${base_param}" | grep -Eq "base_footprint|base_link"; then
    robot_base_frame_match="PASS"
  fi
else
  {
    echo
    echo "## Explore Parameter Check"
    echo '```text'
    echo "explore_node_missing"
    echo '```'
  } >>"${OUT}"
fi

[ "${explore_costmap_topic_match}" = "PASS" ] && [ "${explore_action_name_match}" = "PASS" ] && high_risk_mismatch="NO"
[ "${robot_base_frame_match}" = "PASS" ] && high_risk_frame_mismatch="NO"

{
  echo
  echo "## TF Checks"
  for tfpair in "map odom" "odom base_footprint" "odom base_link" "base_footprint base_link" "base_scan base_link"; do
    echo
    echo "### tf2_echo ${tfpair}"
    echo '```text'
    # shellcheck disable=SC2086
    timeout 5 ros2 run tf2_ros tf2_echo ${tfpair} 2>&1 || true
    echo '```'
  done
  echo
  echo "## TF Frame Sampling"
  echo '```text'
  if topic_exists /tf; then timeout 5 ros2 topic echo /tf --once 2>&1 || true; else echo "/tf missing"; fi
  if topic_exists /tf_static; then timeout 5 ros2 topic echo /tf_static --once 2>&1 || true; else echo "/tf_static missing"; fi
  echo '```'
  echo
  echo "## Topic Samples"
} >>"${OUT}"

for t in /map /scan /odom /cmd_vel /global_costmap/costmap /local_costmap/costmap /explore/frontiers; do
  sample_once "${t}"
done

map_streaming="FAIL"
if topic_exists /map; then
  if timeout 15 bash -c 'ros2 topic echo /map --once >/tmp/ground_v4_map_sample_1.txt 2>&1 && sleep 5 && ros2 topic echo /map --once >/tmp/ground_v4_map_sample_2.txt 2>&1' >/dev/null 2>&1; then
    map_streaming="PASS"
  fi
fi

tf_map_odom="FAIL"
tf_odom_base="FAIL"
timeout 5 ros2 run tf2_ros tf2_echo map odom >/tmp/ground_v4_tf_map_odom.txt 2>&1 && tf_map_odom="PASS"
timeout 5 ros2 run tf2_ros tf2_echo odom base_footprint >/tmp/ground_v4_tf_odom_base.txt 2>&1 && tf_odom_base="PASS"
if [ "${tf_odom_base}" = "FAIL" ]; then
  timeout 5 ros2 run tf2_ros tf2_echo odom base_link >/tmp/ground_v4_tf_odom_baselink.txt 2>&1 && tf_odom_base="PASS"
fi

nav2_lifecycle_active="PASS"
for n in /controller_server /planner_server /behavior_server /bt_navigator /waypoint_follower; do
  if ! lifecycle_get "${n}" | grep -Eiq "active"; then
    nav2_lifecycle_active="FAIL"
  fi
done

map_topic="$(status_from_topic /map)"
scan_topic="$(status_from_topic /scan)"
odom_topic="$(status_from_topic /odom)"
global_costmap="$(status_from_topic /global_costmap/costmap)"
local_costmap="$(status_from_topic /local_costmap/costmap)"
cmd_vel_topic="$(status_from_topic /cmd_vel)"
frontier_topic="$(status_from_topic /explore/frontiers)"
explore_node_status="FAIL"
[ -n "${explore_node}" ] && explore_node_status="PASS"
navigate_to_pose_action="$(status_from_action /navigate_to_pose)"
slam_toolbox_ready_by_map="FAIL"
[ "${map_topic}" = "PASS" ] && [ "${map_streaming}" = "PASS" ] && slam_toolbox_ready_by_map="PASS"

{
  echo
  echo "## PASS_FAIL_TABLE"
  echo
  echo "core_processes_alive=${core_processes_alive}"
  echo "map_topic=${map_topic}"
  echo "map_streaming=${map_streaming}"
  echo "slam_toolbox_ready_by_map=${slam_toolbox_ready_by_map}"
  echo "scan_topic=${scan_topic}"
  echo "odom_topic=${odom_topic}"
  echo "tf_map_odom=${tf_map_odom}"
  echo "tf_odom_base=${tf_odom_base}"
  echo "nav2_lifecycle_active=${nav2_lifecycle_active}"
  echo "navigate_to_pose_action=${navigate_to_pose_action}"
  echo "global_costmap=${global_costmap}"
  echo "local_costmap=${local_costmap}"
  echo "cmd_vel_topic=${cmd_vel_topic}"
  echo "frontier_topic=${frontier_topic}"
  echo "explore_node=${explore_node_status}"
  echo "use_sim_time_consistent=${use_sim_time_consistent}"
  echo "explore_costmap_topic_match=${explore_costmap_topic_match}"
  echo "explore_action_name_match=${explore_action_name_match}"
  echo "robot_base_frame_match=${robot_base_frame_match}"
  echo "high_risk_mismatch=${high_risk_mismatch}"
  echo "high_risk_frame_mismatch=${high_risk_frame_mismatch}"
} >>"${OUT}"

echo "${OUT}"
