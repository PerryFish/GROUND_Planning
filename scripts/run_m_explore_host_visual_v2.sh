#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LATEST="${ROOT}/test-log/latest"
LOG="${LATEST}/m_explore_host_visual_v2.log"
PID_FILE="${LATEST}/m_explore_host_visual_v2.pid"
SUMMARY="${LATEST}/m_explore_host_visual_v2_summary.md"
REPORT="${ROOT}/reports/H7_m_explore_host_visual_v2.md"
PARAM_FILE="${ROOT}/config/explore_lite_ground_v4.yaml"

mkdir -p "${LATEST}" "${ROOT}/reports"
# shellcheck disable=SC1091
source "${ROOT}/scripts/env_ground_explore_host_visual_v2.sh" >"${LATEST}/m_explore_host_visual_v2_env.log" 2>&1 || true

topic_exists() { timeout 5 ros2 topic list 2>/dev/null | grep -Fxq "$1"; }
node_exists() { timeout 5 ros2 node list 2>/dev/null | grep -Fxq "$1"; }
action_exists() { timeout 5 ros2 action list 2>/dev/null | grep -Fxq "$1"; }
lifecycle_active() { timeout 5 ros2 lifecycle get "$1" 2>/dev/null | grep -qi "active"; }

pkg_visible="FAIL"
ros2 pkg prefix explore_lite >/tmp/ground_explore_h7_pkg.$$ 2>&1 && pkg_visible="PASS"
ros2 launch explore_lite explore.launch.py --show-args >"${LATEST}/m_explore_host_visual_v2_show_args.log" 2>&1 || true

core_ready="FAIL"
for _ in $(seq 1 12); do
  if topic_exists "/map" && topic_exists "/scan" && topic_exists "/odom" && topic_exists "/tf" && topic_exists "/tf_static" && action_exists "/navigate_to_pose" && lifecycle_active "/controller_server" && lifecycle_active "/planner_server" && lifecycle_active "/bt_navigator"; then
    core_ready="PASS"
    break
  fi
  sleep 5
done

: >"${LOG}"
if [ "${pkg_visible}" = "PASS" ] && [ "${core_ready}" = "PASS" ]; then
  if [ -r "${PARAM_FILE}" ]; then
    ros2 run explore_lite explore --ros-args --params-file "${PARAM_FILE}" -r /tf:=tf -r /tf_static:=tf_static --log-level debug >"${LOG}" 2>&1 &
  else
    ros2 launch explore_lite explore.launch.py >"${LOG}" 2>&1 &
  fi
  EXPLORE_PID=$!
  echo "${EXPLORE_PID}" >"${PID_FILE}"
else
  EXPLORE_PID=""
fi

sleep 15

read_odom_xy() {
  timeout 8 ros2 topic echo /odom --once 2>/dev/null | awk '
    /position:/ {pos=1}
    pos && /^[[:space:]]*x:/ && x=="" {x=$2}
    pos && /^[[:space:]]*y:/ && y=="" {y=$2}
    END {if (x != "" && y != "") print x, y}'
}

initial_odom="$(read_odom_xy)"
frontier_topic="NONE"
frontier_generated="FAIL"
frontier_count_observed="unknown"
selected_goal_logged="FAIL"
explore_goal_sent="FAIL"
explore_goal_accepted="FAIL"
cmd_vel_nonzero_seen="FAIL"
cmd_vel_nav_nonzero_seen="FAIL"

for _ in $(seq 1 24); do
  sleep 5
  topics="$(timeout 5 ros2 topic list 2>/dev/null || true)"
  if printf '%s\n' "${topics}" | grep -Eq "frontier|explore"; then
    frontier_topic="$(printf '%s\n' "${topics}" | grep -E "frontier|explore" | head -1)"
  fi
  if [ "${frontier_topic}" != "NONE" ]; then
    timeout 4 ros2 topic echo "${frontier_topic}" --once >/tmp/ground_explore_h7_frontier.$$ 2>/dev/null && frontier_generated="PASS"
    frontier_count_observed="$(grep -Ec "ns:|pose:|point|marker" /tmp/ground_explore_h7_frontier.$$ 2>/dev/null || echo unknown)"
  fi
  grep -Eiq "selected|frontier|goal" "${LOG}" && selected_goal_logged="PASS"
  grep -Eiq "Sending goal|NavigateToPose|goal" "${LOG}" && explore_goal_sent="PASS"
  grep -Eiq "Goal accepted|accepted" "${LOG}" && explore_goal_accepted="PASS"
  timeout 3 ros2 topic echo /cmd_vel --once 2>/dev/null | awk '
    /linear:/ {lin=1; ang=0}
    /angular:/ {lin=0; ang=1}
    lin && /^[[:space:]]*x:/ {lx=$2}
    ang && /^[[:space:]]*z:/ {az=$2}
    END {exit !(((lx+0) != 0) || ((az+0) != 0))}' && cmd_vel_nonzero_seen="PASS"
  if topic_exists "/cmd_vel_nav"; then
    timeout 3 ros2 topic echo /cmd_vel_nav --once 2>/dev/null | awk '
      /linear:/ {lin=1; ang=0}
      /angular:/ {lin=0; ang=1}
      lin && /^[[:space:]]*x:/ {lx=$2}
      ang && /^[[:space:]]*z:/ {az=$2}
      END {exit !(((lx+0) != 0) || ((az+0) != 0))}' && cmd_vel_nav_nonzero_seen="PASS"
  fi
done

final_odom="$(read_odom_xy)"
odom_moved_distance_m="0"
if [ -n "${initial_odom}" ] && [ -n "${final_odom}" ]; then
  odom_moved_distance_m="$(awk -v a="${initial_odom}" -v b="${final_odom}" 'BEGIN {
    split(a, p, " "); split(b, q, " "); dx=q[1]-p[1]; dy=q[2]-p[2]; printf "%.4f", sqrt(dx*dx+dy*dy);
  }')"
fi

explore_node="$(node_exists "/explore_node" && echo PASS || echo FAIL)"
rviz_frontier_visible_likely="FAIL"
[ "${frontier_generated}" = "PASS" ] && rviz_frontier_visible_likely="PASS"

m_explore_host_visual_v2="FAIL"
root_cause="explore_lite host visual v2 did not complete frontier/goal/motion."
if [ "${pkg_visible}" = "FAIL" ]; then
  root_cause="explore_lite package is not visible."
elif [ "${core_ready}" = "FAIL" ]; then
  root_cause="Core prerequisites are not ready, so explore_lite was not started."
elif [ "${explore_node}" = "PASS" ] && [ "${frontier_generated}" = "PASS" ] && [ "${explore_goal_sent}" = "PASS" ] && [ "${explore_goal_accepted}" = "PASS" ] && [ "${cmd_vel_nonzero_seen}" = "PASS" ] && awk -v d="${odom_moved_distance_m}" 'BEGIN {exit !(d >= 0.10)}'; then
  m_explore_host_visual_v2="PASS"
  root_cause="explore_lite generated frontier/goal, Nav2 accepted, cmd_vel was nonzero, and odom moved."
elif [ "${explore_node}" = "PASS" ] || [ "${frontier_generated}" = "PASS" ] || [ "${explore_goal_sent}" = "PASS" ]; then
  m_explore_host_visual_v2="PARTIAL"
fi

cat >"${SUMMARY}" <<EOF
# m-explore Host Visual v2 Summary

Generated: $(date -Is)

pkg_visible=${pkg_visible}
core_ready=${core_ready}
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
rviz_frontier_visible_likely=${rviz_frontier_visible_likely}
m_explore_host_visual_v2=${m_explore_host_visual_v2}
root_cause=${root_cause}
EOF

cat >"${REPORT}" <<EOF
# H7 m-explore Host Visual v2

Generated: $(date -Is)

$(cat "${SUMMARY}")

log=${LOG}
EOF

cat "${SUMMARY}"
