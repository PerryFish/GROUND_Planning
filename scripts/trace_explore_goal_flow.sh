#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LOG_DIR="${ROOT}/test-log/latest"
OUT="${LOG_DIR}/explore_goal_flow_trace.md"
mkdir -p "${LOG_DIR}"
# shellcheck disable=SC1091
source "${ROOT}/scripts/env_ground_explore.sh" >/dev/null 2>&1 || true

proc_find() {
  local pattern="$1"
  ps -eo pid=,args= | grep -E "${pattern}" | grep -v grep | grep -v bwrap | grep -v codex-linux-sandbox | grep -v "trace_explore_goal_flow" || true
}
proc_alive() { [ -n "$(proc_find "$1")" ]; }
ros2_nodes() { timeout 10 ros2 node list --no-daemon 2>&1 || timeout 10 ros2 node list 2>&1 || true; }
ros2_topics() { timeout 10 ros2 topic list --no-daemon 2>&1 || timeout 10 ros2 topic list 2>&1 || true; }
ros2_actions() { timeout 10 ros2 action list 2>&1 || true; }

{
  echo "# Ground Explore V4 Explore Goal Flow Trace"
  echo
  echo "Generated: $(date -Iseconds)"
  echo
  echo "## Core Process Check"
  echo '```text'
  echo "[gazebo]"
  proc_find "gazebo|gzserver|gzclient"
  echo "[slam_toolbox]"
  proc_find "slam_toolbox"
  echo "[controller_server]"
  proc_find "controller_server"
  echo '```'
} >"${OUT}"

core_processes_alive="PASS"
if ! proc_alive "gazebo|gzserver|gzclient" || ! proc_alive "slam_toolbox" || ! proc_alive "controller_server"; then
  core_processes_alive="FAIL"
fi

if [ "${core_processes_alive}" = "FAIL" ]; then
  nodes="$(ros2_nodes)"
  topics="$(ros2_topics)"
  actions="$(ros2_actions)"
  {
    echo
    echo "## ROS Graph Snapshot"
    echo "### nodes"
    echo '```text'
    printf '%s\n' "${nodes}"
    echo '```'
    echo "### topics"
    echo '```text'
    printf '%s\n' "${topics}" | grep -Ei "explore|frontier|marker|goal|cmd_vel|odom|map|costmap" || printf '%s\n' "${topics}"
    echo '```'
    echo "### actions"
    echo '```text'
    printf '%s\n' "${actions}"
    echo '```'
    echo
    echo "## Result"
    echo "core_processes_alive=FAIL"
    echo "use_sim_time_consistent=FAIL"
    echo "explore_node=FAIL"
    echo "frontier_generated=FAIL"
    echo "frontier_count_observed=unknown"
    echo "selected_goal_logged=FAIL"
    echo "navigate_action_client_connected=FAIL"
    echo "explore_costmap_topic_match=FAIL"
    echo "robot_base_frame_match=FAIL"
    echo "explore_goal_sent=FAIL"
    echo "explore_goal_accepted=FAIL"
    echo "rejected_goal_pose=NONE"
    echo "rejected_goal_costmap_state=NONE"
    echo "cmd_vel_after_explore=FAIL"
    echo "odom_moved_after_explore_m=0"
    echo "debug_log_used=NO"
    echo "m_explore_patch=NO"
    echo "root_cause=core processes are not alive"
  } >>"${OUT}"
  echo "${OUT}"
  exit 0
fi

debug_log_used="NO"
m_explore_patch="NO"
if ! proc_alive "explore"; then
  {
    echo
    echo "## Explore Startup"
    echo '```text'
    echo "explore process not detected; attempting run_m_explore.sh with debug logging"
    echo '```'
  } >>"${OUT}"
  debug_log_used="YES"
  GROUND_EXPLORE_DEBUG_LOG=1 bash "${ROOT}/scripts/run_m_explore.sh" >>"${LOG_DIR}/m_explore_trace_start.log" 2>&1 || true
  sleep 10
fi

first_x=""
first_y=""
last_x=""
last_y=""
frontier_generated="FAIL"
frontier_count_observed="unknown"
selected_goal_logged="FAIL"
navigate_action_client_connected="FAIL"
explore_goal_sent="FAIL"
explore_goal_accepted="FAIL"
cmd_vel_after_explore="FAIL"
rejected_goal_pose="NONE"
rejected_goal_costmap_state="NONE"
use_sim_time_consistent="FAIL"
explore_costmap_topic_match="FAIL"
robot_base_frame_match="FAIL"

for i in $(seq 0 5 175); do
  nodes="$(ros2_nodes)"
  topics="$(ros2_topics)"
  actions="$(ros2_actions)"
  explore_node="$(printf '%s\n' "${nodes}" | grep -Ei '^/.*explore' | head -1 || true)"
  {
    echo
    echo "## sample_${i}s"
    echo "date=$(date -Iseconds)"
    echo "### explore nodes"
    echo '```text'
    printf '%s\n' "${nodes}" | grep -Ei "explore" || true
    echo '```'
    echo "### explore/frontier topics"
    echo '```text'
    printf '%s\n' "${topics}" | grep -Ei "explore|frontier|marker|goal" || true
    echo '```'
  } >>"${OUT}"

  if printf '%s\n' "${topics}" | grep -Fxq /explore/frontiers; then
    frontier_generated="PASS"
    msg="$(timeout 5 ros2 topic echo /explore/frontiers --once 2>/dev/null || true)"
    count="$(printf '%s\n' "${msg}" | grep -Ec "points:|markers:|pose:|x:" || true)"
    [ "${count}" -gt 0 ] 2>/dev/null && frontier_count_observed="${count}"
  fi

  if [ -n "${explore_node}" ]; then
    if timeout 5 ros2 param get "${explore_node}" use_sim_time 2>&1 | grep -Eiq "true"; then
      use_sim_time_consistent="PASS"
    fi
    einfo="$(timeout 10 ros2 node info "${explore_node}" 2>&1 || true)"
    if printf '%s\n' "${einfo}" | grep -Eq "costmap|/global_costmap/costmap|/local_costmap/costmap"; then
      if printf '%s\n' "${topics}" | grep -Eq "^/global_costmap/costmap$|^/local_costmap/costmap$"; then
        explore_costmap_topic_match="PASS"
      fi
    fi
    if timeout 5 ros2 param get "${explore_node}" robot_base_frame 2>&1 | grep -Eq "base_footprint|base_link"; then
      robot_base_frame_match="PASS"
    fi
    if printf '%s\n' "${einfo}" | grep -Eq "NavigateToPose|/navigate_to_pose"; then
      navigate_action_client_connected="PASS"
    fi
  fi

  if printf '%s\n' "${actions}" | grep -Fxq /navigate_to_pose; then
    ainfo="$(timeout 10 ros2 action info /navigate_to_pose 2>&1 || true)"
    printf '%s\n' "${ainfo}" >>"${LOG_DIR}/navigate_to_pose_action_info_trace.txt"
  fi

  if [ -f "${LOG_DIR}/m_explore.log" ]; then
    hits="$(grep -Ein "frontier|goal|NavigateToPose|failed|abort|timeout|blacklist|costmap|transform|reject|accepted|send_goal" "${LOG_DIR}/m_explore.log" | tail -80 || true)"
    {
      echo "### m_explore keyword hits"
      echo '```text'
      printf '%s\n' "${hits}"
      echo '```'
    } >>"${OUT}"
    printf '%s\n' "${hits}" | grep -Eiq "frontier" && selected_goal_logged="PASS"
    printf '%s\n' "${hits}" | grep -Eiq "send_goal|Sending goal|goal" && explore_goal_sent="PASS"
    printf '%s\n' "${hits}" | grep -Eiq "accepted|Goal accepted" && explore_goal_accepted="PASS"
    if printf '%s\n' "${hits}" | grep -Eiq "reject|abort"; then
      rejected_goal_pose="$(printf '%s\n' "${hits}" | grep -Ei "reject|abort|goal" | tail -1 | sed 's/^[[:space:]]*//')"
      rejected_goal_costmap_state="UNKNOWN_DUE_TO_PARSE_FAIL"
    fi
  fi

  if printf '%s\n' "${topics}" | grep -Fxq /cmd_vel; then
    cmd="$(timeout 3 ros2 topic echo /cmd_vel --once 2>/dev/null || true)"
    if printf '%s\n' "${cmd}" | awk '/^[[:space:]]*(x|z):/{if ($2 > 0.0001 || $2 < -0.0001) found=1} END{exit(found?0:1)}'; then
      cmd_vel_after_explore="PASS"
    fi
  fi
  if printf '%s\n' "${topics}" | grep -Fxq /odom; then
    odom="$(timeout 3 ros2 topic echo /odom --once 2>/dev/null || true)"
    ox="$(printf '%s\n' "${odom}" | awk '/position:/{f=1} f && /^[[:space:]]*x:/{print $2; exit}')"
    oy="$(printf '%s\n' "${odom}" | awk '/position:/{f=1} f && /^[[:space:]]*y:/{print $2; exit}')"
    if [ -n "${ox}" ] && [ -n "${oy}" ]; then
      [ -z "${first_x}" ] && first_x="${ox}" && first_y="${oy}"
      last_x="${ox}"
      last_y="${oy}"
    fi
  fi
  sleep 5
done

odom_moved_after_explore_m="0"
if [ -n "${first_x}" ] && [ -n "${last_x}" ]; then
  odom_moved_after_explore_m="$(awk -v x1="${first_x}" -v y1="${first_y}" -v x2="${last_x}" -v y2="${last_y}" 'BEGIN{dx=x2-x1;dy=y2-y1;printf "%.3f", sqrt(dx*dx+dy*dy)}')"
fi

explore_node_status="FAIL"
ros2_nodes | grep -Eiq "explore" && explore_node_status="PASS"

root_cause="UNKNOWN"
[ "${core_processes_alive}" = "PASS" ] || root_cause="core processes are not alive"
[ "${explore_node_status}" = "PASS" ] || root_cause="explore_lite node is not running"
[ "${frontier_generated}" = "PASS" ] || root_cause="frontier topic/message not observed"
[ "${explore_goal_sent}" = "PASS" ] || root_cause="explore_lite goal send not observed"

{
  echo
  echo "## Result"
  echo "core_processes_alive=${core_processes_alive}"
  echo "use_sim_time_consistent=${use_sim_time_consistent}"
  echo "explore_node=${explore_node_status}"
  echo "frontier_generated=${frontier_generated}"
  echo "frontier_count_observed=${frontier_count_observed}"
  echo "selected_goal_logged=${selected_goal_logged}"
  echo "navigate_action_client_connected=${navigate_action_client_connected}"
  echo "explore_costmap_topic_match=${explore_costmap_topic_match}"
  echo "robot_base_frame_match=${robot_base_frame_match}"
  echo "explore_goal_sent=${explore_goal_sent}"
  echo "explore_goal_accepted=${explore_goal_accepted}"
  echo "rejected_goal_pose=${rejected_goal_pose}"
  echo "rejected_goal_costmap_state=${rejected_goal_costmap_state}"
  echo "cmd_vel_after_explore=${cmd_vel_after_explore}"
  echo "odom_moved_after_explore_m=${odom_moved_after_explore_m}"
  echo "debug_log_used=${debug_log_used}"
  echo "m_explore_patch=${m_explore_patch}"
  echo "root_cause=${root_cause}"
} >>"${OUT}"

echo "${OUT}"
