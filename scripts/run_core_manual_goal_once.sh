#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
RUN_ID="$(date +%Y%m%d_%H%M%S)_core_manual_goal"
RUN_DIR="${ROOT}/test-log/${RUN_ID}"
LATEST="${ROOT}/test-log/latest"
SUMMARY="${RUN_DIR}/core_manual_goal_once_summary.md"

mkdir -p "${RUN_DIR}"
ln -sfn "${RUN_DIR}" "${LATEST}"

export GROUND_EXPLORE_CLEAN_GAZEBO_PATH=1
# shellcheck disable=SC1091
source "${ROOT}/scripts/env_ground_explore.sh" >"${RUN_DIR}/env.log" 2>&1 || true

safe_pkill() {
  local pattern="$1"
  pkill -f "${pattern}" 2>/dev/null || true
}

safe_pkill "explore.launch.py"
safe_pkill "tb3_simulation_launch.py"
safe_pkill "gzserver"
safe_pkill "gzclient"
safe_pkill "gazebo"
safe_pkill "rviz2"
sleep 3

getv() {
  local file="$1"
  local key="$2"
  grep -E "^${key}=" "${file}" 2>/dev/null | tail -1 | cut -d= -f2- || true
}

ros2_nodes() { timeout 10 ros2 node list --no-daemon 2>&1 || timeout 10 ros2 node list 2>&1 || true; }
ros2_topics() { timeout 10 ros2 topic list --no-daemon 2>&1 || timeout 10 ros2 topic list 2>&1 || true; }
ros2_actions() { timeout 10 ros2 action list 2>&1 || true; }
has_line() { printf '%s\n' "$1" | grep -Fxq "$2"; }
lifecycle_active() { timeout 5 ros2 lifecycle get "$1" 2>&1 | grep -Eiq "active"; }

{
  echo "# Ground Explore V4 Core Manual Goal Once"
  echo
  echo "run_id=${RUN_ID}"
  echo "start_time=$(date -Iseconds)"
  echo "ROS_DOMAIN_ID=${ROS_DOMAIN_ID:-}"
  echo "RMW_IMPLEMENTATION=${RMW_IMPLEMENTATION:-}"
  echo "GROUND_EXPLORE_CLEAN_GAZEBO_PATH=${GROUND_EXPLORE_CLEAN_GAZEBO_PATH:-}"
} >"${SUMMARY}"

bash "${ROOT}/scripts/run_tb3_nav2_slam.sh" >"${RUN_DIR}/run_tb3_nav2_slam.stdout" 2>&1 || true

STARTUP="${LATEST}/tb3_nav2_slam_startup_summary.md"
startup_summary_found="FAIL"
[ -f "${STARTUP}" ] && startup_summary_found="PASS"

sleep 10
NODES="$(ros2_nodes)"
TOPICS="$(ros2_topics)"
ACTIONS="$(ros2_actions)"

launch_pid_alive="$(getv "${STARTUP}" launch_pid_alive)"
gazebo_node="$(has_line "${NODES}" /gazebo && echo PASS || echo FAIL)"
turtlebot_spawned="$(getv "${STARTUP}" turtlebot_spawned)"
scan_topic="$(has_line "${TOPICS}" /scan && echo PASS || echo FAIL)"
odom_topic="$(has_line "${TOPICS}" /odom && echo PASS || echo FAIL)"
tf_topic="$(has_line "${TOPICS}" /tf && echo PASS || echo FAIL)"
map_topic="$(has_line "${TOPICS}" /map && echo PASS || echo FAIL)"
navigate_to_pose_action="$(has_line "${ACTIONS}" /navigate_to_pose && echo PASS || echo FAIL)"

slam_toolbox_node="$(has_line "${NODES}" /slam_toolbox && echo PASS || echo FAIL)"
controller_server_node="$(has_line "${NODES}" /controller_server && echo PASS || echo FAIL)"
planner_server_node="$(has_line "${NODES}" /planner_server && echo PASS || echo FAIL)"
bt_navigator_node="$(has_line "${NODES}" /bt_navigator && echo PASS || echo FAIL)"

nav2_managed_nodes_active="PASS"
for n in /controller_server /planner_server /bt_navigator /behavior_server /waypoint_follower; do
  lifecycle_active "${n}" || nav2_managed_nodes_active="FAIL"
done

startup_status_raw="$(getv "${STARTUP}" tb3_nav2_slam_startup)"
[ -n "${startup_status_raw}" ] || startup_status_raw="UNKNOWN"
startup_status_override="NONE"
core_runtime_ready="FAIL"
if [ "${gazebo_node}" = "PASS" ] && [ "${slam_toolbox_node}" = "PASS" ] && \
   [ "${controller_server_node}" = "PASS" ] && [ "${planner_server_node}" = "PASS" ] && \
   [ "${bt_navigator_node}" = "PASS" ] && [ "${scan_topic}" = "PASS" ] && \
   [ "${odom_topic}" = "PASS" ] && [ "${tf_topic}" = "PASS" ] && [ "${map_topic}" = "PASS" ] && \
   [ "${navigate_to_pose_action}" = "PASS" ] && [ "${nav2_managed_nodes_active}" = "PASS" ]; then
  core_runtime_ready="PASS"
fi

if [ "${startup_status_raw}" = "FAIL" ] && [ "${core_runtime_ready}" = "PASS" ]; then
  startup_status_override="CONTINUE_BY_CORE_READY"
fi

if [ "${startup_status_raw}" != "FAIL" ] || [ "${startup_status_override}" = "CONTINUE_BY_CORE_READY" ]; then
  bash "${ROOT}/scripts/test_nav2_manual_goal.sh" >"${RUN_DIR}/test_nav2_manual_goal.stdout" 2>&1 || true
else
  echo "manual_goal_skipped=startup_failed_and_core_not_ready" >"${RUN_DIR}/test_nav2_manual_goal.stdout"
fi

MANUAL="${LATEST}/nav2_manual_goal_test.md"
nav2_manual_goal_result="$(getv "${MANUAL}" nav2_manual_goal_result)"
manual_goal_accepted="$(getv "${MANUAL}" manual_goal_accepted)"
nav2_plan_seen="$(getv "${MANUAL}" nav2_plan_seen)"
manual_cmd_vel_nonzero_seen="$(getv "${MANUAL}" cmd_vel_nonzero_seen)"
manual_odom_moved_distance_m="$(getv "${MANUAL}" odom_moved_distance_m)"
root_cause="$(getv "${MANUAL}" root_cause)"

[ -n "${nav2_manual_goal_result}" ] || nav2_manual_goal_result="NOT_RUN"
[ -n "${manual_goal_accepted}" ] || manual_goal_accepted="NOT_RUN"
[ -n "${nav2_plan_seen}" ] || nav2_plan_seen="NOT_RUN"
[ -n "${manual_cmd_vel_nonzero_seen}" ] || manual_cmd_vel_nonzero_seen="NOT_RUN"
[ -n "${manual_odom_moved_distance_m}" ] || manual_odom_moved_distance_m="NOT_RUN"
[ -n "${root_cause}" ] || root_cause="core_runtime_ready=${core_runtime_ready}; startup_status_raw=${startup_status_raw}"

{
  echo
  echo "startup_summary_found=${startup_summary_found}"
  echo "launch_pid_alive=${launch_pid_alive:-FAIL}"
  echo "gazebo_node=${gazebo_node}"
  echo "turtlebot_spawned=${turtlebot_spawned:-FAIL}"
  echo "scan_topic=${scan_topic}"
  echo "odom_topic=${odom_topic}"
  echo "tf_topic=${tf_topic}"
  echo "map_topic=${map_topic}"
  echo "slam_toolbox_node=${slam_toolbox_node}"
  echo "controller_server_node=${controller_server_node}"
  echo "planner_server_node=${planner_server_node}"
  echo "bt_navigator_node=${bt_navigator_node}"
  echo "navigate_to_pose_action=${navigate_to_pose_action}"
  echo "nav2_managed_nodes_active=${nav2_managed_nodes_active}"
  echo "startup_status_raw=${startup_status_raw}"
  echo "startup_status_override=${startup_status_override}"
  echo "core_runtime_ready=${core_runtime_ready}"
  echo "nav2_manual_goal_result=${nav2_manual_goal_result}"
  echo "manual_goal_accepted=${manual_goal_accepted}"
  echo "nav2_plan_seen=${nav2_plan_seen}"
  echo "manual_cmd_vel_nonzero_seen=${manual_cmd_vel_nonzero_seen}"
  echo "manual_odom_moved_distance_m=${manual_odom_moved_distance_m}"
  echo "root_cause=${root_cause}"
} >>"${SUMMARY}"

echo "${SUMMARY}"
