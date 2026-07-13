#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LATEST="${ROOT}/test-log/latest"
PARAM_FILE="${ROOT}/config/explore_lite_ground_v4.yaml"
LOG="${LATEST}/host_explore_lite_final.log"
SUMMARY="${LATEST}/host_explore_lite_final_summary.md"

if [ -n "${GROUND_EXPLORE_RUN_DIR:-}" ]; then
  mkdir -p "${GROUND_EXPLORE_RUN_DIR}"
  rm -f "${LATEST}"
  ln -s "${GROUND_EXPLORE_RUN_DIR}" "${LATEST}"
elif [ ! -e "${LATEST}" ]; then
  RUN_ID="$(date +%Y%m%d_%H%M%S)_host_explore_lite_final"
  RUN_DIR="${ROOT}/test-log/${RUN_ID}"
  mkdir -p "${RUN_DIR}"
  ln -s "${RUN_DIR}" "${LATEST}"
fi
mkdir -p "${LATEST}/ros-log"

# shellcheck disable=SC1091
source "${ROOT}/scripts/env_ground_explore_host_final.sh" >"${LATEST}/host_explore_lite_env.log" 2>&1 || true
export ROS_LOG_DIR="${LATEST}/ros-log"

topic_exists() { timeout 5 ros2 topic list 2>/dev/null | grep -Fxq "$1"; }
node_exists() { timeout 5 ros2 node list 2>/dev/null | grep -Fxq "$1"; }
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
  grep -h "^${key}=" "${LATEST}/host_manual_goal_final_summary.md" 2>/dev/null | tail -1 | cut -d= -f2-
}

bash "${ROOT}/scripts/snapshot_host_ros_graph_final.sh" >"${LATEST}/host_explore_lite_precheck_snapshot.log" 2>&1 || true

manual_gate=FAIL
if [ "$(manual_value host_manual_goal_final)" = "PASS" ]; then
  manual_gate=PASS
elif [ "$(manual_value nav2_plan_seen)" = "PASS" ] && [ "$(manual_value cmd_vel_nonzero_seen)" = "PASS" ] && awk -v d="$(manual_value odom_moved_distance_m || echo 0)" 'BEGIN {exit !(d >= 0.10)}'; then
  manual_gate=PASS
fi

explore_lite_pkg_visible=FAIL
ros2 pkg prefix explore_lite >"${LATEST}/host_explore_lite_pkg_prefix.log" 2>&1 && explore_lite_pkg_visible=PASS
ros2 launch explore_lite explore.launch.py --show-args >"${LATEST}/host_explore_lite_show_args.log" 2>&1 || true

: >"${LOG}"
if [ "${manual_gate}" = "PASS" ] && [ "${explore_lite_pkg_visible}" = "PASS" ]; then
  if [ -r "${PARAM_FILE}" ]; then
    ros2 run explore_lite explore --ros-args --params-file "${PARAM_FILE}" -r /tf:=tf -r /tf_static:=tf_static --log-level debug >"${LOG}" 2>&1 &
  else
    ros2 launch explore_lite explore.launch.py >"${LOG}" 2>&1 &
  fi
  echo "$!" >"${LATEST}/host_explore_lite_final.pid"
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
navigate_feedback_logged=FAIL
costmap_warning_logged=FAIL
goal_rejected_or_aborted_logged=FAIL
odom_moved_distance_m=0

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
    timeout 4 ros2 topic echo "${frontier_topic}" --once >"${LATEST}/host_explore_lite_frontier_sample.log" 2>/dev/null && frontier_generated=PASS
    frontier_count_observed="$(grep -Ec "marker|pose|point|ns:" "${LATEST}/host_explore_lite_frontier_sample.log" 2>/dev/null || echo unknown)"
  fi
  grep -Eiq "selected|frontier|goal" "${LOG}" && selected_goal_logged=PASS
  grep -Eiq "Sending goal|NavigateToPose|goal" "${LOG}" && explore_goal_sent=PASS
  grep -Eiq "Goal accepted|accepted" "${LOG}" && explore_goal_accepted=PASS
  grep -Eiq "feedback|distance_remaining|navigation_time" "${LOG}" && navigate_feedback_logged=PASS
  grep -Eiq "costmap|out of bounds|clearing|inflation|obstacle" "${LOG}" && costmap_warning_logged=PASS
  grep -Eiq "reject|rejected|abort|aborted|failed" "${LOG}" && goal_rejected_or_aborted_logged=PASS
  if topic_exists /cmd_vel && cmd_vel_nonzero /cmd_vel; then
    cmd_vel_nonzero_seen=PASS
  fi
  if topic_exists /cmd_vel_nav && cmd_vel_nonzero /cmd_vel_nav; then
    cmd_vel_nav_nonzero_seen=PASS
  fi
done

final_odom="$(read_odom_xy)"
if [ -n "${initial_odom}" ] && [ -n "${final_odom}" ]; then
  odom_moved_distance_m="$(awk -v a="${initial_odom}" -v b="${final_odom}" 'BEGIN {split(a,p," "); split(b,q," "); dx=q[1]-p[1]; dy=q[2]-p[2]; printf "%.4f", sqrt(dx*dx+dy*dy)}')"
fi

host_explore_lite_final=FAIL
recommended_next_step=FIX_FRONTIER
root_cause="explore_lite did not close frontier/goal/motion."
if [ "${manual_gate}" = "FAIL" ]; then
  recommended_next_step=FIX_NAV2
  root_cause="Manual goal gate did not pass; explore_lite was not started."
elif [ "${explore_lite_pkg_visible}" = "FAIL" ]; then
  recommended_next_step=FIX_FRONTIER
  root_cause="explore_lite package is not visible."
elif [ "${explore_node}" = "PASS" ] && [ "${frontier_generated}" = "PASS" ] && [ "${explore_goal_sent}" = "PASS" ] && [ "${explore_goal_accepted}" = "PASS" ] && { [ "${cmd_vel_nonzero_seen}" = "PASS" ] || [ "${cmd_vel_nav_nonzero_seen}" = "PASS" ]; } && awk -v d="${odom_moved_distance_m}" 'BEGIN {exit !(d >= 0.20)}'; then
  host_explore_lite_final=PASS
  recommended_next_step=RUN_300S_VALIDATION
  root_cause="explore_lite generated frontiers, sent accepted goals, and moved the robot."
elif [ "${explore_goal_sent}" = "PASS" ] && [ "${explore_goal_accepted}" = "FAIL" ]; then
  host_explore_lite_final=PARTIAL
  recommended_next_step=FIX_GOAL_REJECT
  root_cause="explore_lite sent a goal but Nav2 did not accept it."
elif [ "${frontier_generated}" = "PASS" ] && [ "${explore_goal_sent}" = "FAIL" ]; then
  host_explore_lite_final=PARTIAL
  recommended_next_step=FIX_COSTMAP
  root_cause="Frontiers were generated but no navigation goal was sent."
elif [ "${explore_node}" = "PASS" ]; then
  host_explore_lite_final=PARTIAL
fi

cat >"${SUMMARY}" <<EOF
# Host Explore Lite Final Summary

Generated: $(date -Is)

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
navigate_feedback_logged=${navigate_feedback_logged}
costmap_warning_logged=${costmap_warning_logged}
goal_rejected_or_aborted_logged=${goal_rejected_or_aborted_logged}
odom_moved_distance_m=${odom_moved_distance_m}
host_explore_lite_final=${host_explore_lite_final}
recommended_next_step=${recommended_next_step}
root_cause=${root_cause}
EOF
cat "${SUMMARY}"
