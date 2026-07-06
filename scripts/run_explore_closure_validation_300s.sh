#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LOG_DIR="${ROOT}/test-log/latest"
OUT="${LOG_DIR}/explore_closure_validation_300s_summary.md"
SAMPLE_LOG="${LOG_DIR}/explore_closure_validation_300s_samples.log"

mkdir -p "${LOG_DIR}"
export GROUND_EXPLORE_CLEAN_GAZEBO_PATH=1
# shellcheck disable=SC1091
source "${ROOT}/scripts/env_ground_explore.sh" >/dev/null 2>&1 || true

proc_find() {
  local pattern="$1"
  ps -eo pid=,args= | grep -E "${pattern}" | grep -v grep | grep -v bwrap | grep -v codex-linux-sandbox | grep -v "run_explore_closure_validation_300s" || true
}
proc_alive() { [ -n "$(proc_find "$1")" ]; }
ros2_topics() { timeout 10 ros2 topic list --no-daemon 2>&1 || timeout 10 ros2 topic list 2>&1 || true; }
ros2_actions() { timeout 10 ros2 action list 2>&1 || true; }
topic_exists() { printf '%s\n' "${TOPICS:-}" | grep -Fxq "$1"; }
action_exists() { printf '%s\n' "${ACTIONS:-}" | grep -Fxq "$1"; }
kv_from_file() {
  local file="$1"
  local key="$2"
  local default="$3"
  if [ -f "${file}" ]; then
    grep -E "^${key}=" "${file}" | tail -1 | cut -d= -f2- || printf '%s\n' "${default}"
  else
    printf '%s\n' "${default}"
  fi
}

pkill -f "explore.launch.py" || true
pkill -f "explore_lite.*explore" || true
pkill -f "/explore" || true

core_processes_alive="PASS"
if ! proc_alive "gazebo|gzserver|gzclient" || ! proc_alive "slam_toolbox" || ! proc_alive "controller_server"; then
  core_processes_alive="FAIL"
fi

explore_lite_pkg_visible="FAIL"
timeout 8 ros2 pkg prefix explore_lite >/tmp/ground_v4_explore_pkg_check.txt 2>&1 && explore_lite_pkg_visible="PASS"

{
  echo "# Ground Explore V4 Explore Closure Validation 300s"
  echo
  echo "Generated: $(date -Iseconds)"
  echo
  echo "core_processes_alive=${core_processes_alive}"
  echo "explore_lite_pkg_visible=${explore_lite_pkg_visible}"
} >"${OUT}"

if [ "${core_processes_alive}" != "PASS" ] || [ "${explore_lite_pkg_visible}" != "PASS" ]; then
  {
    echo "nav2_manual_goal_result=FAIL"
    echo "manual_cmd_vel_nonzero_seen=FAIL"
    echo "manual_odom_moved_distance_m=0"
    echo "explore_node=FAIL"
    echo "frontier_generated=FAIL"
    echo "explore_goal_sent=FAIL"
    echo "explore_goal_accepted=FAIL"
    echo "explore_cmd_vel_nonzero_seen=FAIL"
    echo "explore_odom_moved_distance_m=0"
    echo "costmap_out_of_bounds_warning=$(grep -Eiq 'Robot is out of bounds|Sensor origin .* out of map bounds' "${LOG_DIR}/tb3_nav2_slam.log" 2>/dev/null && echo YES || echo NO)"
    echo "explore_closure_validation_300s=PARTIAL"
    echo "root_cause=core processes or explore_lite package are not available in this run; start tb3_nav2_slam first and rerun validation."
  } >>"${OUT}"
  echo "${OUT}"
  exit 0
fi

bash "${ROOT}/scripts/diagnose_planning_chain.sh" >>"${SAMPLE_LOG}" 2>&1 || true
bash "${ROOT}/scripts/test_nav2_manual_goal.sh" >>"${SAMPLE_LOG}" 2>&1 || true

manual_result="$(kv_from_file "${LOG_DIR}/nav2_manual_goal_test.md" nav2_manual_goal_result FAIL)"
manual_cmd="$(kv_from_file "${LOG_DIR}/nav2_manual_goal_test.md" cmd_vel_nonzero_seen FAIL)"
manual_dist="$(kv_from_file "${LOG_DIR}/nav2_manual_goal_test.md" odom_moved_distance_m 0)"

if [ "${manual_result}" = "PASS" ]; then
  GROUND_EXPLORE_DEBUG_LOG=1 bash "${ROOT}/scripts/run_m_explore.sh" >>"${SAMPLE_LOG}" 2>&1 || true
  sleep 15
  bash "${ROOT}/scripts/trace_explore_goal_flow.sh" >>"${SAMPLE_LOG}" 2>&1 || true
fi

first_x=""
first_y=""
last_x=""
last_y=""
cmd_nonzero_count=0
map_msg_count=0
frontier_msg_count=0
plan_msg_count=0
action_feedback_count=0

for i in $(seq 0 5 295); do
  TOPICS="$(ros2_topics)"
  ACTIONS="$(ros2_actions)"
  {
    echo "sample=${i} date=$(date -Iseconds)"
    echo "actions=$(printf '%s' "${ACTIONS}" | tr '\n' ' ')"
  } >>"${SAMPLE_LOG}"
  if topic_exists /odom; then
    odom="$(timeout 3 ros2 topic echo /odom --once 2>/dev/null || true)"
    ox="$(printf '%s\n' "${odom}" | awk '/position:/{f=1} f && /^[[:space:]]*x:/{print $2; exit}')"
    oy="$(printf '%s\n' "${odom}" | awk '/position:/{f=1} f && /^[[:space:]]*y:/{print $2; exit}')"
    if [ -n "${ox}" ] && [ -n "${oy}" ]; then
      [ -z "${first_x}" ] && first_x="${ox}" && first_y="${oy}"
      last_x="${ox}"
      last_y="${oy}"
      echo "odom=${ox},${oy}" >>"${SAMPLE_LOG}"
    fi
  fi
  if topic_exists /cmd_vel; then
    cmd="$(timeout 3 ros2 topic echo /cmd_vel --once 2>/dev/null || true)"
    if printf '%s\n' "${cmd}" | awk '/^[[:space:]]*(x|z):/{if ($2 > 0.0001 || $2 < -0.0001) found=1} END{exit(found?0:1)}'; then
      cmd_nonzero_count=$((cmd_nonzero_count + 1))
    fi
  fi
  if topic_exists /map && timeout 3 ros2 topic echo /map --once >/dev/null 2>&1; then map_msg_count=$((map_msg_count + 1)); fi
  if topic_exists /explore/frontiers && timeout 3 ros2 topic echo /explore/frontiers --once >/dev/null 2>&1; then frontier_msg_count=$((frontier_msg_count + 1)); fi
  if topic_exists /plan && timeout 3 ros2 topic echo /plan --once >/dev/null 2>&1; then plan_msg_count=$((plan_msg_count + 1)); fi
  if action_exists /navigate_to_pose; then action_feedback_count=$((action_feedback_count + 1)); fi
  sleep 5
done

explore_dist="0"
if [ -n "${first_x}" ] && [ -n "${last_x}" ]; then
  explore_dist="$(awk -v x1="${first_x}" -v y1="${first_y}" -v x2="${last_x}" -v y2="${last_y}" 'BEGIN{dx=x2-x1;dy=y2-y1;printf "%.3f", sqrt(dx*dx+dy*dy)}')"
fi

trace="${LOG_DIR}/explore_goal_flow_trace.md"
explore_node="$(kv_from_file "${trace}" explore_node FAIL)"
frontier_generated="$(kv_from_file "${trace}" frontier_generated FAIL)"
explore_goal_sent="$(kv_from_file "${trace}" explore_goal_sent FAIL)"
explore_goal_accepted="$(kv_from_file "${trace}" explore_goal_accepted FAIL)"
explore_cmd="$(kv_from_file "${trace}" cmd_vel_after_explore FAIL)"

explore_closure_validation_300s="PARTIAL"
if [ "${manual_result}" = "PASS" ] && [ "${explore_node}" = "PASS" ] && [ "${frontier_generated}" = "PASS" ] && \
   [ "${explore_goal_sent}" = "PASS" ] && [ "${explore_goal_accepted}" = "PASS" ] && [ "${explore_cmd}" = "PASS" ] && \
   awk -v d="${explore_dist}" 'BEGIN{exit(d>=0.3?0:1)}'; then
  explore_closure_validation_300s="PASS"
fi

{
  echo "nav2_manual_goal_result=${manual_result}"
  echo "manual_cmd_vel_nonzero_seen=${manual_cmd}"
  echo "manual_odom_moved_distance_m=${manual_dist}"
  echo "explore_node=${explore_node}"
  echo "frontier_generated=${frontier_generated}"
  echo "explore_goal_sent=${explore_goal_sent}"
  echo "explore_goal_accepted=${explore_goal_accepted}"
  echo "explore_cmd_vel_nonzero_seen=${explore_cmd}"
  echo "explore_odom_moved_distance_m=${explore_dist}"
  echo "cmd_vel_nonzero_count=${cmd_nonzero_count}"
  echo "map_msg_count=${map_msg_count}"
  echo "frontier_msg_count=${frontier_msg_count}"
  echo "plan_msg_count=${plan_msg_count}"
  echo "action_feedback_count=${action_feedback_count}"
  echo "costmap_out_of_bounds_warning=$(grep -Eiq 'Robot is out of bounds|Sensor origin .* out of map bounds' "${LOG_DIR}/tb3_nav2_slam.log" 2>/dev/null && echo YES || echo NO)"
  echo "explore_closure_validation_300s=${explore_closure_validation_300s}"
  echo "root_cause=$(kv_from_file "${trace}" root_cause 'manual goal or explore goal chain not fully closed')"
} >>"${OUT}"

echo "${OUT}"
