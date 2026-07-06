#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LOG_DIR="${ROOT}/test-log/latest"
OUT="${LOG_DIR}/explore_short_validation_90s_summary.md"
mkdir -p "${LOG_DIR}"

# shellcheck disable=SC1091
source "${ROOT}/scripts/env_ground_explore.sh" >/dev/null 2>&1 || true

proc_find() {
  local pattern="$1"
  ps -eo pid=,args= | grep -E "${pattern}" | grep -v grep | grep -v bwrap | grep -v codex-linux-sandbox | grep -v "run_explore_short_validation_90s" || true
}
proc_alive() { [ -n "$(proc_find "$1")" ]; }
ros2_topics() { timeout 8 ros2 topic list --no-daemon 2>&1 || timeout 8 ros2 topic list 2>&1 || true; }
ros2_actions() { timeout 8 ros2 action list 2>&1 || true; }
topic_exists() { printf '%s\n' "${TOPICS:-}" | grep -Fxq "$1"; }
action_exists() { printf '%s\n' "${ACTIONS:-}" | grep -Fxq "$1"; }

ensure_core() {
  if proc_alive "gazebo|gzserver|gzclient" && proc_alive "slam_toolbox" && proc_alive "controller_server"; then
    return 0
  fi
  timeout 90 bash "${ROOT}/scripts/run_tb3_nav2_slam.sh" >/tmp/ground_v4_short_core_start.txt 2>&1 || true
}

odom_xy() {
  local odom ox oy
  odom="$(timeout 4 ros2 topic echo /odom --once 2>/dev/null || true)"
  ox="$(printf '%s\n' "${odom}" | awk '/position:/{f=1} f && /^[[:space:]]*x:/{print $2; exit}')"
  oy="$(printf '%s\n' "${odom}" | awk '/position:/{f=1} f && /^[[:space:]]*y:/{print $2; exit}')"
  printf '%s %s\n' "${ox:-UNKNOWN}" "${oy:-UNKNOWN}"
}

ensure_core
TOPICS="$(ros2_topics)"
ACTIONS="$(ros2_actions)"

core_ready="FAIL"
if topic_exists /map && topic_exists /scan && topic_exists /odom && topic_exists /tf && action_exists /navigate_to_pose; then
  core_ready="PASS"
fi

explore_lite_pkg_visible="FAIL"
timeout 8 ros2 pkg prefix explore_lite >/tmp/ground_v4_short_explore_prefix.txt 2>&1 && explore_lite_pkg_visible="PASS"

bash "${ROOT}/scripts/diagnose_planning_chain.sh" >/tmp/ground_v4_short_planning.txt 2>&1 || true
bash "${ROOT}/scripts/test_nav2_manual_goal.sh" >/tmp/ground_v4_short_manual.txt 2>&1 || true

nav2_manual_goal_result="$(grep -E '^nav2_manual_goal_result=' "${LOG_DIR}/nav2_manual_goal_test.md" 2>/dev/null | tail -1 | cut -d= -f2-)"
manual_cmd_vel_nonzero_seen="$(grep -E '^cmd_vel_nonzero_seen=' "${LOG_DIR}/nav2_manual_goal_test.md" 2>/dev/null | tail -1 | cut -d= -f2-)"
manual_odom_moved_distance_m="$(grep -E '^odom_moved_distance_m=' "${LOG_DIR}/nav2_manual_goal_test.md" 2>/dev/null | tail -1 | cut -d= -f2-)"

if [ "${nav2_manual_goal_result:-FAIL}" = "PASS" ]; then
  bash "${ROOT}/scripts/run_m_explore.sh" >/tmp/ground_v4_short_explore_start.txt 2>&1 || true
  sleep 10
fi

first_xy="$(odom_xy)"
first_x="$(printf '%s\n' "${first_xy}" | awk '{print $1}')"
first_y="$(printf '%s\n' "${first_xy}" | awk '{print $2}')"
frontier_generated="FAIL"
explore_goal_sent="FAIL"
explore_goal_accepted="FAIL"
explore_cmd_vel_nonzero_seen="FAIL"
costmap_warning="NO"

{
  echo "# Ground Explore V4 Explore Short Validation 90s"
  echo
  echo "Generated: $(date -Iseconds)"
  echo
  echo "## Samples"
} >"${OUT}"

for i in $(seq 0 5 90); do
  TOPICS="$(ros2_topics)"
  ACTIONS="$(ros2_actions)"
  xy="$(odom_xy)"
  cmd="$(timeout 3 ros2 topic echo /cmd_vel --once 2>/dev/null || true)"
  if printf '%s\n' "${cmd}" | awk '/^[[:space:]]*(x|z):/{if ($2 > 0.0001 || $2 < -0.0001) found=1} END{exit(found?0:1)}'; then
    explore_cmd_vel_nonzero_seen="PASS"
  fi
  if printf '%s\n' "${TOPICS}" | grep -Eiq "frontier|/marker"; then
    frontier_generated="PASS"
  fi
  if [ -f "${LOG_DIR}/m_explore.log" ]; then
    hits="$(grep -Ein "frontier|goal|accepted|NavigateToPose|costmap|out of bounds" "${LOG_DIR}/m_explore.log" | tail -40 || true)"
    printf '%s\n' "${hits}" | grep -Eiq "goal|NavigateToPose" && explore_goal_sent="PASS"
    printf '%s\n' "${hits}" | grep -Eiq "accepted|Goal accepted" && explore_goal_accepted="PASS"
    printf '%s\n' "${hits}" | grep -Eiq "out of bounds|costmap" && costmap_warning="YES"
  fi
  if grep -RniE "Robot is out of bounds|Sensor origin .* out of map bounds" "${LOG_DIR}" >/dev/null 2>&1; then
    costmap_warning="YES"
  fi
  {
    echo
    echo "sample_${i}s:"
    echo "odom_pose=${xy}"
    echo "cmd_vel_nonzero_seen=${explore_cmd_vel_nonzero_seen}"
    echo "frontier_generated=${frontier_generated}"
    echo "explore_goal_sent=${explore_goal_sent}"
    echo "explore_goal_accepted=${explore_goal_accepted}"
    echo "navigate_to_pose_present=$(printf '%s\n' "${ACTIONS}" | grep -Fxq /navigate_to_pose && echo PASS || echo FAIL)"
    echo "plan_topic_present=$(printf '%s\n' "${TOPICS}" | grep -Eq '^/plan$|^/received_global_plan$|^/global_plan$' && echo PASS || echo FAIL)"
    echo "costmap_warning=${costmap_warning}"
  } >>"${OUT}"
  sleep 5
done

last_xy="$(odom_xy)"
last_x="$(printf '%s\n' "${last_xy}" | awk '{print $1}')"
last_y="$(printf '%s\n' "${last_xy}" | awk '{print $2}')"
explore_odom_moved_distance_m="0"
if [ "${first_x}" != "UNKNOWN" ] && [ "${last_x}" != "UNKNOWN" ]; then
  explore_odom_moved_distance_m="$(awk -v x1="${first_x}" -v y1="${first_y}" -v x2="${last_x}" -v y2="${last_y}" 'BEGIN{dx=x2-x1;dy=y2-y1;printf "%.3f", sqrt(dx*dx+dy*dy)}')"
fi

explore_node="FAIL"
proc_alive "explore" && explore_node="PASS"

explore_short_validation_90s="FAIL"
if [ "${core_ready}" = "PASS" ] && [ "${explore_lite_pkg_visible}" = "PASS" ] && \
   [ "${nav2_manual_goal_result:-FAIL}" = "PASS" ] && [ "${manual_cmd_vel_nonzero_seen:-FAIL}" = "PASS" ] && \
   awk -v d="${manual_odom_moved_distance_m:-0}" 'BEGIN{exit(d>=0.2?0:1)}' && \
   [ "${explore_node}" = "PASS" ] && [ "${frontier_generated}" = "PASS" ] && \
   [ "${explore_goal_sent}" = "PASS" ] && [ "${explore_goal_accepted}" = "PASS" ] && \
   [ "${explore_cmd_vel_nonzero_seen}" = "PASS" ] && \
   awk -v d="${explore_odom_moved_distance_m}" 'BEGIN{exit(d>=0.2?0:1)}'; then
  explore_short_validation_90s="PASS"
elif [ "${core_ready}" = "PASS" ] || [ "${nav2_manual_goal_result:-FAIL}" = "PASS" ] || [ "${explore_node}" = "PASS" ]; then
  explore_short_validation_90s="PARTIAL"
fi

{
  echo
  echo "## Result"
  echo "core_ready=${core_ready}"
  echo "explore_lite_pkg_visible=${explore_lite_pkg_visible}"
  echo "nav2_manual_goal_result=${nav2_manual_goal_result:-FAIL}"
  echo "manual_cmd_vel_nonzero_seen=${manual_cmd_vel_nonzero_seen:-FAIL}"
  echo "manual_odom_moved_distance_m=${manual_odom_moved_distance_m:-0}"
  echo "explore_node=${explore_node}"
  echo "frontier_generated=${frontier_generated}"
  echo "explore_goal_sent=${explore_goal_sent}"
  echo "explore_goal_accepted=${explore_goal_accepted}"
  echo "explore_cmd_vel_nonzero_seen=${explore_cmd_vel_nonzero_seen}"
  echo "explore_odom_moved_distance_m=${explore_odom_moved_distance_m}"
  echo "costmap_out_of_bounds_warning=${costmap_warning}"
  echo "explore_short_validation_90s=${explore_short_validation_90s}"
} >>"${OUT}"

echo "${OUT}"
