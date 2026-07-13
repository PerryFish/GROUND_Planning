#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LATEST="${ROOT}/test-log/latest"
RUN_DIR="${GROUND_EXPLORE_RUN_DIR:-${LATEST}}"
if [ -L "${RUN_DIR}" ]; then RUN_DIR="$(readlink -f "${RUN_DIR}")"; fi
mkdir -p "${RUN_DIR}/logs" "${RUN_DIR}/summaries" "${RUN_DIR}/ros-log"
rm -f "${LATEST}"
ln -s "${RUN_DIR}" "${LATEST}"
SUMMARY="${RUN_DIR}/explore_lite_v3_summary.md"
BASE_PARAM="${ROOT}/config/explore_lite_ground_v4.yaml"
RUN_PARAM="${RUN_DIR}/explore_lite_ground_v3_runtime.yaml"
LOG="${RUN_DIR}/logs/explore_lite_v3.log"

# shellcheck disable=SC1091
source "${ROOT}/scripts/env_ground_explore_host_final.sh" >"${RUN_DIR}/logs/explore_lite_v3_env.log" 2>&1 || true
export HOME="/home/nuaa"
export ROS_LOG_DIR="${RUN_DIR}/ros-log"

topic_exists() { timeout 5 ros2 topic list 2>/dev/null | grep -Fxq "$1"; }
node_exists() { timeout 5 ros2 node list 2>/dev/null | grep -Fxq "$1"; }
tf_ok() {
  local parent="$1" child="$2" log="${RUN_DIR}/logs/explore_lite_v3_tf_${parent}_${child}.log"
  timeout 6 ros2 run tf2_ros tf2_echo "${parent}" "${child}" >"${log}" 2>&1 && grep -q "Translation:" "${log}"
}
cmd_vel_nonzero() {
  local topic="$1"
  timeout 3 ros2 topic echo "${topic}" --once 2>/dev/null |
    awk '/linear:/ {lin=1; ang=0} /angular:/ {lin=0; ang=1} lin && /^[[:space:]]*x:/ {lx=$2} ang && /^[[:space:]]*z:/ {az=$2} END {exit !(((lx+0)!=0)||((az+0)!=0))}'
}
read_odom_xy() {
  timeout 8 ros2 topic echo /odom --once 2>/dev/null | awk '/position:/ {p=1} p && /^[[:space:]]*x:/ && x=="" {x=$2} p && /^[[:space:]]*y:/ && y=="" {y=$2} END {if (x != "" && y != "") print x, y}'
}
manual_value() {
  local key="$1"
  grep -h "^${key}=" "${RUN_DIR}/manual_goal_v3_summary.md" 2>/dev/null | tail -1 | cut -d= -f2-
}

manual_gate=FAIL
if [ "$(manual_value manual_goal_v3)" = "PASS" ]; then
  manual_gate=PASS
elif [ "$(manual_value nav2_plan_seen)" = "PASS" ] && { [ "$(manual_value cmd_vel_nonzero_seen)" = "PASS" ] || [ "$(manual_value cmd_vel_nav_nonzero_seen)" = "PASS" ]; } && awk -v d="$(manual_value odom_moved_distance_m || echo 0)" 'BEGIN {exit !(d >= 0.10)}'; then
  manual_gate=PASS
fi

explore_lite_pkg_visible=FAIL
ros2 pkg prefix explore_lite >"${RUN_DIR}/logs/explore_lite_v3_pkg_prefix.log" 2>&1 && explore_lite_pkg_visible=PASS

base_frame=base_footprint
if ! tf_ok map base_footprint && tf_ok map base_link; then
  base_frame=base_link
fi
if [ -r "${BASE_PARAM}" ]; then
  sed "s/robot_base_frame:.*/robot_base_frame: ${base_frame}/" "${BASE_PARAM}" >"${RUN_PARAM}" 2>/dev/null || cp "${BASE_PARAM}" "${RUN_PARAM}"
else
  cat >"${RUN_PARAM}" <<EOF
explore_node:
  ros__parameters:
    use_sim_time: true
    robot_base_frame: ${base_frame}
    costmap_topic: /map
    costmap_updates_topic: /map_updates
    visualize: true
EOF
fi

: >"${LOG}"
if [ "${manual_gate}" = "PASS" ] && [ "${explore_lite_pkg_visible}" = "PASS" ]; then
  ros2 run explore_lite explore --ros-args --params-file "${RUN_PARAM}" -r /tf:=tf -r /tf_static:=tf_static --log-level debug >"${LOG}" 2>&1 &
  echo "$!" >"${RUN_DIR}/explore_lite_v3.pid"
fi

sleep 10
initial_odom="$(read_odom_xy)"
explore_node=FAIL
frontier_topic=NONE
frontier_generated=FAIL
frontier_count_observed=unknown
selected_goal_logged=FAIL
explore_goal_sent=FAIL
explore_goal_accepted=FAIL
cmd_vel_nonzero_seen=FAIL
cmd_vel_nav_nonzero_seen=FAIL
odom_moved_distance_m=0
goal_rejected_or_aborted_logged=FAIL
costmap_warning_logged=FAIL

sample_loops=$(( ${GROUND_EXPLORE_EXPLORE_SAMPLE_SECONDS:-180} / 5 ))
[ "${sample_loops}" -gt 0 ] || sample_loops=36
for _ in $(seq 1 "${sample_loops}"); do
  sleep 5
  node_exists /explore_node && explore_node=PASS
  node_exists /explore && explore_node=PASS
  topics="$(timeout 5 ros2 topic list 2>/dev/null || true)"
  if printf '%s\n' "${topics}" | grep -Eq "frontier|explore"; then
    frontier_topic="$(printf '%s\n' "${topics}" | grep -E "frontier|explore" | head -1)"
  fi
  if [ "${frontier_topic}" != "NONE" ]; then
    timeout 4 ros2 topic echo "${frontier_topic}" --once >"${RUN_DIR}/logs/explore_lite_v3_frontier_sample.log" 2>/dev/null && frontier_generated=PASS
    frontier_count_observed="$(grep -Ec "marker|pose|point|ns:" "${RUN_DIR}/logs/explore_lite_v3_frontier_sample.log" 2>/dev/null || echo unknown)"
  fi
  grep -Eiq "selected|frontier|goal" "${LOG}" && selected_goal_logged=PASS
  grep -Eiq "Sending goal|NavigateToPose|goal" "${LOG}" && explore_goal_sent=PASS
  grep -Eiq "Goal accepted|accepted" "${LOG}" && explore_goal_accepted=PASS
  grep -Eiq "reject|rejected|abort|aborted|failed" "${LOG}" && goal_rejected_or_aborted_logged=PASS
  grep -Eiq "costmap|out of bounds|clearing|inflation|obstacle" "${LOG}" && costmap_warning_logged=PASS
  if topic_exists /cmd_vel && cmd_vel_nonzero /cmd_vel; then cmd_vel_nonzero_seen=PASS; fi
  if topic_exists /cmd_vel_nav && cmd_vel_nonzero /cmd_vel_nav; then cmd_vel_nav_nonzero_seen=PASS; fi
done

final_odom="$(read_odom_xy)"
if [ -n "${initial_odom}" ] && [ -n "${final_odom}" ]; then
  odom_moved_distance_m="$(awk -v a="${initial_odom}" -v b="${final_odom}" 'BEGIN {split(a,p," "); split(b,q," "); dx=q[1]-p[1]; dy=q[2]-p[2]; printf "%.4f", sqrt(dx*dx+dy*dy)}')"
fi

explore_lite_v3=FAIL
root_cause="explore_lite did not close frontier/goal/motion."
if [ "${manual_gate}" = "FAIL" ]; then
  root_cause="Manual-goal gate did not pass; explore_lite was not started."
elif [ "${explore_lite_pkg_visible}" = "FAIL" ]; then
  root_cause="explore_lite package is not visible."
elif [ "${explore_node}" = "PASS" ] && [ "${frontier_generated}" = "PASS" ] && [ "${explore_goal_sent}" = "PASS" ] && [ "${explore_goal_accepted}" = "PASS" ] && { [ "${cmd_vel_nonzero_seen}" = "PASS" ] || [ "${cmd_vel_nav_nonzero_seen}" = "PASS" ]; } && awk -v d="${odom_moved_distance_m}" 'BEGIN {exit !(d >= 0.20)}'; then
  explore_lite_v3=PASS
  root_cause="explore_lite generated frontiers, sent accepted goals, and moved the robot."
elif [ "${explore_node}" = "PASS" ] || [ "${frontier_generated}" = "PASS" ]; then
  explore_lite_v3=PARTIAL
  root_cause="explore_lite started, but frontier/goal/motion evidence was incomplete."
fi

cat >"${SUMMARY}" <<EOF
# Explore Lite V3 Summary

Generated: $(date -Is)

manual_gate=${manual_gate}
robot_base_frame=${base_frame}
explore_lite_pkg_visible=${explore_lite_pkg_visible}
explore_node=${explore_node}
frontier_topic=${frontier_topic}
frontier_generated=${frontier_generated}
frontier_count_observed=${frontier_count_observed}
selected_goal_logged=${selected_goal_logged}
explore_goal_sent=${explore_goal_sent}
explore_goal_accepted=${explore_goal_accepted}
cmd_vel_nonzero_seen=${cmd_vel_nonzero_seen}
cmd_vel_nav_nonzero_seen=${cmd_vel_nav_nonzero_seen}
odom_moved_distance_m=${odom_moved_distance_m}
goal_rejected_or_aborted_logged=${goal_rejected_or_aborted_logged}
costmap_warning_logged=${costmap_warning_logged}
explore_lite_v3=${explore_lite_v3}
root_cause=${root_cause}
EOF
cat "${SUMMARY}"
