#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LOG_DIR="${ROOT}/test-log/latest"
OUT="${LOG_DIR}/nav2_manual_goal_test.md"
mkdir -p "${LOG_DIR}"
# shellcheck disable=SC1091
source "${ROOT}/scripts/env_ground_explore.sh" >/dev/null 2>&1 || true

ros2_topics() { timeout 10 ros2 topic list --no-daemon 2>&1 || timeout 10 ros2 topic list 2>&1 || true; }
ros2_nodes() { timeout 10 ros2 node list --no-daemon 2>&1 || timeout 10 ros2 node list 2>&1 || true; }
ros2_actions() { timeout 10 ros2 action list 2>&1 || true; }
topic_exists() { printf '%s\n' "${TOPICS:-}" | grep -Fxq "$1"; }
node_exists() { printf '%s\n' "${NODES:-}" | grep -Fxq "$1"; }
action_exists() { printf '%s\n' "${ACTIONS:-}" | grep -Fxq "$1"; }
topic_has_publisher() {
  timeout 5 ros2 topic info "$1" -v 2>&1 | grep -Eiq "Publisher count:[[:space:]]*[1-9]|Publishers:[[:space:]]*[1-9]"
}
status_topic() { topic_exists "$1" && echo PASS || echo FAIL; }
status_node() { node_exists "$1" && echo PASS || echo FAIL; }
status_action() { action_exists "$1" && echo PASS || echo FAIL; }
status_lifecycle_active() {
  timeout 5 ros2 lifecycle get "$1" 2>&1 | grep -Eiq "active" && echo PASS || echo FAIL
}

write_fail_core() {
  {
    echo "# Ground Explore V4 Nav2 Manual Goal Test"
    echo
    echo "Generated: $(date -Iseconds)"
    echo
    echo "core_runtime_ready=FAIL"
    echo "core_processes_alive=FAIL"
    echo "use_sim_time_consistent=FAIL"
    echo "navigate_to_pose_action=${navigate_to_pose_action:-FAIL}"
    echo "manual_goal_generation_method=FAIL"
    echo "manual_goal_pose=NONE"
    echo "manual_goal_accepted=FAIL"
    echo "nav2_plan_seen=FAIL"
    echo "cmd_vel_nonzero_seen=FAIL"
    echo "odom_moved_distance_m=0"
    echo "nav2_manual_goal_result=FAIL"
    echo "root_cause=${core_root_cause:-基础仿真或 Nav2/SLAM 核心运行条件不满足，不能执行有效手动 goal 测试}"
    echo
    echo "## Next Command"
    echo '```bash'
    echo "cd ${ROOT} && bash scripts/run_tb3_nav2_slam.sh"
    echo '```'
  } >"${OUT}"
  echo "${OUT}"
}

deadline=$((SECONDS + 90))
while [ "${SECONDS}" -lt "${deadline}" ]; do
  NODES="$(ros2_nodes)"
  TOPICS="$(ros2_topics)"
  ACTIONS="$(ros2_actions)"
  if node_exists /gazebo && node_exists /slam_toolbox && node_exists /controller_server && \
     node_exists /planner_server && node_exists /bt_navigator && \
     topic_exists /map && topic_exists /odom && topic_exists /scan && topic_exists /tf && \
     action_exists /navigate_to_pose; then
    break
  fi
  sleep 5
done

NODES="$(ros2_nodes)"
TOPICS="$(ros2_topics)"
ACTIONS="$(ros2_actions)"
navigate_to_pose_action="FAIL"
action_exists /navigate_to_pose && navigate_to_pose_action="PASS"

gazebo_node="$(status_node /gazebo)"
slam_toolbox_node="$(status_node /slam_toolbox)"
controller_server_node="$(status_node /controller_server)"
planner_server_node="$(status_node /planner_server)"
bt_navigator_node="$(status_node /bt_navigator)"
scan_topic="$(status_topic /scan)"
odom_topic="$(status_topic /odom)"
tf_topic="$(status_topic /tf)"
map_topic="$(status_topic /map)"

nav2_lifecycle_active="PASS"
for n in /controller_server /planner_server /bt_navigator /behavior_server /waypoint_follower; do
  [ "$(status_lifecycle_active "${n}")" = "PASS" ] || nav2_lifecycle_active="FAIL"
done

core_runtime_ready="FAIL"
core_root_cause="UNKNOWN"
if [ "${gazebo_node}" = "PASS" ] && [ "${slam_toolbox_node}" = "PASS" ] && \
   [ "${controller_server_node}" = "PASS" ] && [ "${planner_server_node}" = "PASS" ] && \
   [ "${bt_navigator_node}" = "PASS" ] && [ "${scan_topic}" = "PASS" ] && \
   [ "${odom_topic}" = "PASS" ] && [ "${tf_topic}" = "PASS" ] && [ "${map_topic}" = "PASS" ] && \
   [ "${navigate_to_pose_action}" = "PASS" ] && [ "${nav2_lifecycle_active}" = "PASS" ]; then
  core_runtime_ready="PASS"
else
  core_root_cause="core_runtime_ready failed: gazebo=${gazebo_node}, slam=${slam_toolbox_node}, controller=${controller_server_node}, planner=${planner_server_node}, bt=${bt_navigator_node}, scan=${scan_topic}, odom=${odom_topic}, tf=${tf_topic}, map=${map_topic}, action=${navigate_to_pose_action}, lifecycle=${nav2_lifecycle_active}"
fi

if [ "${core_runtime_ready}" != "PASS" ]; then
  write_fail_core
  exit 0
fi

{
  echo "# Ground Explore V4 Nav2 Manual Goal Test"
  echo
  echo "Generated: $(date -Iseconds)"
  echo
  echo "## Core Runtime Check"
  echo '```text'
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
  echo "nav2_lifecycle_active=${nav2_lifecycle_active}"
  echo "core_runtime_ready=${core_runtime_ready}"
  echo '```'
} >"${OUT}"

use_sim_time_consistent="PASS"
for n in /controller_server /planner_server /bt_navigator /slam_toolbox; do
  if ! timeout 5 ros2 param get "${n}" use_sim_time 2>&1 | grep -Eiq "true"; then
    use_sim_time_consistent="FAIL"
  fi
done

tf_ok="FAIL"
timeout 5 ros2 run tf2_ros tf2_echo map odom >/tmp/ground_v4_manual_tf_map_odom.txt 2>&1 && \
  timeout 5 ros2 run tf2_ros tf2_echo odom base_footprint >/tmp/ground_v4_manual_tf_odom_base.txt 2>&1 && tf_ok="PASS"

first_odom="$(timeout 5 ros2 topic echo /odom --once 2>/dev/null || true)"
first_x="$(printf '%s\n' "${first_odom}" | awk '/position:/{f=1} f && /^[[:space:]]*x:/{print $2; exit}')"
first_y="$(printf '%s\n' "${first_odom}" | awk '/position:/{f=1} f && /^[[:space:]]*y:/{print $2; exit}')"

manual_goal_generation_method="FAIL"
manual_goal_pose="NONE"
goal_x=""
goal_y=""
goal_yaw="0.0"
goal_qz="0.0"
goal_qw="1.0"
base_frame_used="NONE"

tf_sample="$(timeout 5 ros2 run tf2_ros tf2_echo map base_footprint 2>&1 || true)"
base_frame_used="base_footprint"
if ! printf '%s\n' "${tf_sample}" | grep -q "Translation:"; then
  tf_sample="$(timeout 5 ros2 run tf2_ros tf2_echo map base_link 2>&1 || true)"
  base_frame_used="base_link"
fi

if printf '%s\n' "${tf_sample}" | grep -q "Translation:"; then
  cur_xy="$(printf '%s\n' "${tf_sample}" | sed -n 's/.*Translation: *\[\([^,]*\), *\([^,]*\),.*/\1 \2/p' | head -1)"
  cur_x="$(printf '%s\n' "${cur_xy}" | awk '{print $1}')"
  cur_y="$(printf '%s\n' "${cur_xy}" | awk '{print $2}')"
  parsed_yaw="$(printf '%s\n' "${tf_sample}" | sed -n 's/.*RPY (radian).* \[\([^,]*\), *\([^,]*\), *\([^]]*\)\].*/\3/p' | head -1)"
  goal_yaw="${parsed_yaw:-0.0}"
  goal_x="$(awk -v x="${cur_x:-0}" -v yaw="${goal_yaw}" 'BEGIN{printf "%.3f", x + 0.8*cos(yaw)}')"
  goal_y="$(awk -v y="${cur_y:-0}" -v yaw="${goal_yaw}" 'BEGIN{printf "%.3f", y + 0.8*sin(yaw)}')"
  goal_qz="$(awk -v yaw="${goal_yaw}" 'BEGIN{printf "%.6f", sin(yaw/2.0)}')"
  goal_qw="$(awk -v yaw="${goal_yaw}" 'BEGIN{printf "%.6f", cos(yaw/2.0)}')"
  manual_goal_generation_method="tf_forward_0.8m"
else
  goal_x="0.5"
  goal_y="0.0"
  manual_goal_generation_method="fallback_fixed_pose"
fi
manual_goal_pose="${goal_x},${goal_y},${goal_yaw},map"

goal_yaml="{pose: {header: {frame_id: 'map'}, pose: {position: {x: ${goal_x}, y: ${goal_y}, z: 0.0}, orientation: {z: ${goal_qz}, w: ${goal_qw}}}}}"
goal_out="$(timeout 60 ros2 action send_goal /navigate_to_pose nav2_msgs/action/NavigateToPose "${goal_yaml}" --feedback 2>&1 || true)"
manual_goal_accepted="FAIL"
printf '%s\n' "${goal_out}" | grep -Eiq "accepted|Goal accepted" && manual_goal_accepted="PASS"

cmd_vel_nonzero_seen="FAIL"
nav2_plan_seen="FAIL"
last_x="${first_x:-}"
last_y="${first_y:-}"

for _ in $(seq 1 30); do
  TOPICS="$(ros2_topics)"
  if topic_exists /plan || topic_exists /received_global_plan || topic_exists /global_plan; then
    nav2_plan_seen="PASS"
  fi
  if topic_exists /cmd_vel; then
    cmd="$(timeout 3 ros2 topic echo /cmd_vel --once 2>/dev/null || true)"
    if printf '%s\n' "${cmd}" | awk '/^[[:space:]]*(x|z):/{if ($2 > 0.0001 || $2 < -0.0001) found=1} END{exit(found?0:1)}'; then
      cmd_vel_nonzero_seen="PASS"
    fi
  fi
  odom="$(timeout 3 ros2 topic echo /odom --once 2>/dev/null || true)"
  ox="$(printf '%s\n' "${odom}" | awk '/position:/{f=1} f && /^[[:space:]]*x:/{print $2; exit}')"
  oy="$(printf '%s\n' "${odom}" | awk '/position:/{f=1} f && /^[[:space:]]*y:/{print $2; exit}')"
  [ -n "${ox}" ] && last_x="${ox}"
  [ -n "${oy}" ] && last_y="${oy}"
  sleep 2
done

odom_moved_distance_m="0"
if [ -n "${first_x:-}" ] && [ -n "${last_x:-}" ]; then
  odom_moved_distance_m="$(awk -v x1="${first_x}" -v y1="${first_y}" -v x2="${last_x}" -v y2="${last_y}" 'BEGIN{dx=x2-x1;dy=y2-y1;printf "%.3f", sqrt(dx*dx+dy*dy)}')"
fi

nav2_manual_goal_result="FAIL"
if [ "${navigate_to_pose_action}" = "PASS" ] && [ "${manual_goal_accepted}" = "PASS" ] && [ "${nav2_plan_seen}" = "PASS" ] && [ "${cmd_vel_nonzero_seen}" = "PASS" ]; then
  if awk -v d="${odom_moved_distance_m}" 'BEGIN{exit(d>=0.2?0:1)}'; then
    nav2_manual_goal_result="PASS"
  else
    nav2_manual_goal_result="PARTIAL"
  fi
elif [ "${manual_goal_accepted}" = "PASS" ] || [ "${nav2_plan_seen}" = "PASS" ]; then
  nav2_manual_goal_result="PARTIAL"
fi

root_cause="UNKNOWN"
[ "${navigate_to_pose_action}" = "PASS" ] || root_cause="A.action 不存在"
[ "${use_sim_time_consistent}" = "PASS" ] || root_cause="J.use_sim_time 不一致"
[ "${tf_ok}" = "PASS" ] || root_cause="G.TF/costmap 不通"
[ "${manual_goal_accepted}" = "PASS" ] || root_cause="C.goal rejected or not accepted"
[ "${nav2_plan_seen}" = "PASS" ] || root_cause="D.planner 不产 path"
[ "${cmd_vel_nonzero_seen}" = "PASS" ] || root_cause="E.controller 不产 cmd_vel"
if [ "${cmd_vel_nonzero_seen}" = "PASS" ] && awk -v d="${odom_moved_distance_m}" 'BEGIN{exit(d<0.2?0:1)}'; then
  root_cause="F.cmd_vel 非零但 odom 不动"
fi

{
  echo
  echo "## Goal Generation"
  echo '```text'
  echo "base_frame_used=${base_frame_used}"
  echo "current_map_pose=${cur_x:-unknown},${cur_y:-unknown},${goal_yaw},map"
  echo "manual_goal_generation_method=${manual_goal_generation_method}"
  echo "manual_goal_pose=${manual_goal_pose}"
  echo '```'
  echo
  echo "## Action Output"
  echo '```text'
  printf '%s\n' "${goal_out}" | tail -120
  echo '```'
  echo
  echo "## Result"
  echo "core_runtime_ready=${core_runtime_ready}"
  echo "core_processes_alive=${core_runtime_ready}"
  echo "gazebo_node=${gazebo_node}"
  echo "slam_toolbox_node=${slam_toolbox_node}"
  echo "controller_server_node=${controller_server_node}"
  echo "planner_server_node=${planner_server_node}"
  echo "bt_navigator_node=${bt_navigator_node}"
  echo "nav2_lifecycle_active=${nav2_lifecycle_active}"
  echo "use_sim_time_consistent=${use_sim_time_consistent}"
  echo "navigate_to_pose_action=${navigate_to_pose_action}"
  echo "manual_goal_generation_method=${manual_goal_generation_method}"
  echo "manual_goal_pose=${manual_goal_pose}"
  echo "manual_goal_accepted=${manual_goal_accepted}"
  echo "nav2_plan_seen=${nav2_plan_seen}"
  echo "cmd_vel_nonzero_seen=${cmd_vel_nonzero_seen}"
  echo "odom_moved_distance_m=${odom_moved_distance_m}"
  echo "nav2_manual_goal_result=${nav2_manual_goal_result}"
  echo "root_cause=${root_cause}"
} >>"${OUT}"

echo "${OUT}"
