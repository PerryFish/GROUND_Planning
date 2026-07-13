#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LATEST="${ROOT}/test-log/latest"
RUN_DIR="${GROUND_EXPLORE_RUN_DIR:-${LATEST}}"
if [ -L "${RUN_DIR}" ]; then RUN_DIR="$(readlink -f "${RUN_DIR}")"; fi
mkdir -p "${RUN_DIR}/logs" "${RUN_DIR}/summaries" "${RUN_DIR}/ros-log"
SUMMARY="${RUN_DIR}/explore_lite_v8_2_summary.md"
PARAM="${RUN_DIR}/explore_lite_v8_2_runtime.yaml"
LOG="${RUN_DIR}/logs/explore_lite_v8_2.log"
BASE_FRAME="${NAV2_BASE_FRAME:-base_link}"
TIMEOUT_SEC="${V8_2_EXPLORE_TIMEOUT_SEC:-180}"

# shellcheck disable=SC1091
source "${ROOT}/scripts/env_ground_explore_host_final.sh" >"${RUN_DIR}/logs/explore_lite_v8_2_env.log" 2>&1 || true
export HOME="/home/nuaa"
export ROS_DOMAIN_ID="${GROUND_EXPLORE_ROS_DOMAIN_ID:-158}"
export ROS_LOCALHOST_ONLY=1
export RMW_IMPLEMENTATION=rmw_fastrtps_cpp
export FASTDDS_BUILTIN_TRANSPORTS=UDPv4
export ROS_LOG_DIR="${RUN_DIR}/ros-log"

topic_exists() { timeout 5 ros2 topic list 2>/dev/null | grep -Fxq "$1"; }
node_exists_match() { timeout 5 ros2 node list 2>/dev/null | grep -Eq "$1"; }
cmd_nonzero() {
  timeout 3 ros2 topic echo /cmd_vel --once 2>/dev/null |
    awk '/linear:/ {lin=1; ang=0} /angular:/ {lin=0; ang=1} lin && /^[[:space:]]*x:/ {lx=$2} ang && /^[[:space:]]*z:/ {az=$2} END {exit !(((lx+0)!=0)||((az+0)!=0))}'
}
odom_xy() {
  timeout 5 ros2 topic echo /odom --once 2>/dev/null | awk '/position:/ {p=1} p && /^[[:space:]]*x:/ && x=="" {x=$2} p && /^[[:space:]]*y:/ && y=="" {y=$2} END {if (x != "" && y != "") print x, y}'
}

manual_result="$(grep -h '^manual_goal_test=' "${RUN_DIR}/manual_goal_v8_2_summary.md" 2>/dev/null | tail -1 | cut -d= -f2-)"
if [ "${manual_result}" != "PASS" ] && [ "${manual_result}" != "PARTIAL" ]; then
  cat >"${SUMMARY}" <<EOF
explore_lite_test=SKIP
failure_class=MANUAL_GOAL_NOT_PASSED
EOF
  cat "${SUMMARY}"
  exit 0
fi

explore_lite_pkg_visible=FAIL
ros2 pkg prefix explore_lite >"${RUN_DIR}/logs/explore_lite_v8_2_pkg_prefix.log" 2>&1 && explore_lite_pkg_visible=PASS
cat >"${PARAM}" <<EOF
explore_node:
  ros__parameters:
    use_sim_time: true
    robot_base_frame: ${BASE_FRAME}
    global_frame: map
    costmap_topic: /map
    costmap_updates_topic: /map_updates
    visualize: true
    planner_frequency: 0.5
    progress_timeout: 60.0
    transform_tolerance: 1.0
    min_frontier_size: 0.3
EOF

explore_node_started=FAIL
frontier_marker_count=0
frontier_count=0
explore_goal_count=0
nav2_goal_count=0
path_count=0
cmd_vel_nonzero_count=0
map_updates_count=0
tf_warning_count=0
costmap_out_of_bounds_count=0
robot_flip_detected=NO
odom_distance_explore_m=0
frontier_topic=NONE
selected_goal_logged=FAIL
explore_goal_sent=FAIL
explore_goal_accepted=FAIL

if [ "${explore_lite_pkg_visible}" = "PASS" ]; then
  ros2 run explore_lite explore --ros-args --params-file "${PARAM}" --log-level debug >"${LOG}" 2>&1 &
  echo "$!" >"${RUN_DIR}/explore_lite_v8_2.pid"
fi

sleep 8
initial_odom="$(odom_xy)"
loops=$(( TIMEOUT_SEC / 5 ))
[ "${loops}" -gt 0 ] || loops=24
for _ in $(seq 1 "${loops}"); do
  sleep 5
  node_exists_match "explore" && explore_node_started=PASS
  topics="$(timeout 5 ros2 topic list 2>/dev/null || true)"
  frontier_topic="$(printf '%s\n' "${topics}" | grep -E 'frontier|explore' | head -1 || true)"
  [ -n "${frontier_topic}" ] || frontier_topic=NONE
  if [ "${frontier_topic}" != "NONE" ]; then
    timeout 3 ros2 topic echo "${frontier_topic}" --once >"${RUN_DIR}/logs/explore_lite_v8_2_frontier_sample.log" 2>/dev/null && frontier_count=$((frontier_count + 1))
  fi
  topic_exists /map_updates && map_updates_count=$((map_updates_count + 1))
  timeout 3 ros2 topic echo /plan --once >"${RUN_DIR}/logs/explore_lite_v8_2_plan_sample.log" 2>/dev/null && path_count=$((path_count + 1))
  cmd_nonzero && cmd_vel_nonzero_count=$((cmd_vel_nonzero_count + 1)) || true
  grep -Eiq "frontier|selected" "${LOG}" && selected_goal_logged=PASS
  grep -Eiq "Sending goal|NavigateToPose|goal" "${LOG}" && explore_goal_sent=PASS
  grep -Eiq "accepted|Goal accepted" "${LOG}" && explore_goal_accepted=PASS
  grep -Eiq "TF_|transform|lookupTransform" "${LOG}" && tf_warning_count=$((tf_warning_count + 1))
  grep -Eiq "out of bounds|Sensor origin" "${LOG}" && costmap_out_of_bounds_count=$((costmap_out_of_bounds_count + 1))
done
final_odom="$(odom_xy)"
if [ -n "${initial_odom}" ] && [ -n "${final_odom}" ]; then
  odom_distance_explore_m="$(awk -v a="${initial_odom}" -v b="${final_odom}" 'BEGIN {split(a,p," "); split(b,q," "); dx=q[1]-p[1]; dy=q[2]-p[2]; printf "%.4f", sqrt(dx*dx+dy*dy)}')"
fi

explore_lite_test=FAIL
failure_class=ROBOT_NOT_MOVING
if [ "${explore_lite_pkg_visible}" != "PASS" ]; then
  failure_class=EXPLORE_PACKAGE_MISSING
elif [ "${explore_node_started}" != "PASS" ]; then
  failure_class=EXPLORE_NODE_NOT_STARTED
elif [ "${frontier_count}" = "0" ] && [ "${explore_goal_sent}" != "PASS" ]; then
  failure_class=EXPLORE_NO_FRONTIER
elif [ "${explore_goal_sent}" != "PASS" ]; then
  failure_class=EXPLORE_GOAL_NOT_SENT
elif [ "${path_count}" = "0" ]; then
  failure_class=NAV2_NO_PLAN
elif [ "${cmd_vel_nonzero_count}" = "0" ]; then
  failure_class=CONTROLLER_NO_CMD_VEL
elif ! awk -v d="${odom_distance_explore_m}" 'BEGIN {exit !(d >= 0.20)}'; then
  failure_class=ROBOT_NOT_MOVING
elif [ "${costmap_out_of_bounds_count}" -gt 0 ]; then
  failure_class=COSTMAP_OUT_OF_BOUNDS_DURING_EXPLORE
else
  explore_lite_test=PASS
  failure_class=NONE
fi

cat >"${SUMMARY}" <<EOF
explore_lite_pkg_visible=${explore_lite_pkg_visible}
explore_node_started=${explore_node_started}
frontier_topic=${frontier_topic}
frontier_marker_count=${frontier_marker_count}
frontier_count=${frontier_count}
frontier_generated=$([ "${frontier_count}" -gt 0 ] && echo PASS || echo FAIL)
selected_goal_logged=${selected_goal_logged}
explore_goal_sent=${explore_goal_sent}
explore_goal_accepted=${explore_goal_accepted}
nav2_goal_count=${nav2_goal_count}
path_count=${path_count}
cmd_vel_nonzero_count=${cmd_vel_nonzero_count}
odom_distance_explore_m=${odom_distance_explore_m}
map_updates_count=${map_updates_count}
tf_warning_count=${tf_warning_count}
costmap_out_of_bounds_count=${costmap_out_of_bounds_count}
robot_flip_detected=${robot_flip_detected}
explore_lite_test=${explore_lite_test}
failure_class=${failure_class}
EOF
cat "${SUMMARY}"
