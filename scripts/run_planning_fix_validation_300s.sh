#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
STAMP="$(date +%Y%m%d_%H%M%S)_planning"
RUN_DIR="${ROOT}/test-log/${STAMP}"
LATEST="${ROOT}/test-log/latest"
SUMMARY="${LATEST}/planning_fix_validation_300s_summary.md"

mkdir -p "${RUN_DIR}"
rm -rf "${LATEST}"
ln -s "${RUN_DIR}" "${LATEST}"
# shellcheck disable=SC1091
source "${ROOT}/scripts/env_ground_explore.sh" >"${LATEST}/env.log" 2>&1 || true

proc_find() {
  local pattern="$1"
  ps -eo pid=,args= | grep -E "${pattern}" | grep -v grep | grep -v bwrap | grep -v codex-linux-sandbox | grep -v "run_planning_fix_validation_300s" || true
}
proc_alive() { [ -n "$(proc_find "$1")" ]; }
topics() { timeout 10 ros2 topic list --no-daemon 2>&1 || timeout 10 ros2 topic list 2>&1 || true; }

{
  echo "# Ground Explore V4 Planning Fix Validation 300s"
  echo
  echo "Generated: $(date -Iseconds)"
  echo
  echo "## Cleanup"
  echo '```bash'
  echo 'pkill -f "tb3_simulation_launch.py" || true'
  echo 'pkill -f "explore.launch.py" || true'
  echo 'pkill -f "gzserver" || true'
  echo 'pkill -f "gzclient" || true'
  echo 'pkill -f "gazebo" || true'
  echo 'pkill -f "rviz2" || true'
  echo '```'
} >"${LATEST}/planning_fix_validation_300s_samples.md"

pkill -f "tb3_simulation_launch.py" || true
pkill -f "explore.launch.py" || true
pkill -f "gzserver" || true
pkill -f "gzclient" || true
pkill -f "gazebo" || true
pkill -f "rviz2" || true
sleep 3

bash "${ROOT}/scripts/run_tb3_nav2_slam.sh" >>"${LATEST}/planning_fix_validation_300s_samples.md" 2>&1 || true
sleep 45

bash "${ROOT}/scripts/diagnose_planning_chain.sh" >>"${LATEST}/planning_fix_validation_300s_samples.md" 2>&1 || true
bash "${ROOT}/scripts/test_nav2_manual_goal.sh" >>"${LATEST}/planning_fix_validation_300s_samples.md" 2>&1 || true

manual_result="$(grep -E '^nav2_manual_goal_result=' "${LATEST}/nav2_manual_goal_test.md" 2>/dev/null | tail -1 | cut -d= -f2 || true)"
if ! proc_alive "gazebo|gzserver|gzclient" || ! proc_alive "slam_toolbox" || ! proc_alive "controller_server"; then
  bash "${ROOT}/scripts/trace_explore_goal_flow.sh" >>"${LATEST}/planning_fix_validation_300s_samples.md" 2>&1 || true
  {
    echo "# Ground Explore V4 Planning Fix Validation 300s Summary"
    echo
    echo "Generated: $(date -Iseconds)"
    echo "core_processes_alive=FAIL"
    echo "use_sim_time_consistent=$(grep -E '^use_sim_time_consistent=' "${LATEST}/planning_chain_diagnosis.md" 2>/dev/null | tail -1 | cut -d= -f2 || echo FAIL)"
    echo "explore_costmap_topic_match=$(grep -E '^explore_costmap_topic_match=' "${LATEST}/planning_chain_diagnosis.md" 2>/dev/null | tail -1 | cut -d= -f2 || echo FAIL)"
    echo "robot_base_frame_match=$(grep -E '^robot_base_frame_match=' "${LATEST}/planning_chain_diagnosis.md" 2>/dev/null | tail -1 | cut -d= -f2 || echo FAIL)"
    echo "nav2_manual_goal_result=${manual_result:-FAIL}"
    echo "navigate_to_pose_action=$(grep -E '^navigate_to_pose_action=' "${LATEST}/planning_chain_diagnosis.md" 2>/dev/null | tail -1 | cut -d= -f2 || echo FAIL)"
    echo "nav2_plan_seen=$(grep -E '^nav2_plan_seen=' "${LATEST}/nav2_manual_goal_test.md" 2>/dev/null | tail -1 | cut -d= -f2 || echo FAIL)"
    echo "cmd_vel_nonzero_seen=$(grep -E '^cmd_vel_nonzero_seen=' "${LATEST}/nav2_manual_goal_test.md" 2>/dev/null | tail -1 | cut -d= -f2 || echo FAIL)"
    echo "manual_goal_odom_moved_distance_m=$(grep -E '^odom_moved_distance_m=' "${LATEST}/nav2_manual_goal_test.md" 2>/dev/null | tail -1 | cut -d= -f2 || echo 0)"
    echo "explore_node=$(grep -E '^explore_node=' "${LATEST}/explore_goal_flow_trace.md" 2>/dev/null | tail -1 | cut -d= -f2 || echo FAIL)"
    echo "frontier_generated=$(grep -E '^frontier_generated=' "${LATEST}/explore_goal_flow_trace.md" 2>/dev/null | tail -1 | cut -d= -f2 || echo FAIL)"
    echo "explore_goal_sent=$(grep -E '^explore_goal_sent=' "${LATEST}/explore_goal_flow_trace.md" 2>/dev/null | tail -1 | cut -d= -f2 || echo FAIL)"
    echo "explore_goal_accepted=$(grep -E '^explore_goal_accepted=' "${LATEST}/explore_goal_flow_trace.md" 2>/dev/null | tail -1 | cut -d= -f2 || echo FAIL)"
    echo "explore_cmd_vel_nonzero_seen=FAIL"
    echo "explore_odom_moved_distance_m=0"
    echo "cmd_vel_nonzero_count=0"
    echo "map_message_presence_count=0"
    echo "frontier_message_presence_count=0"
    echo "plan_topic_presence_count=0"
    echo "planning_fix_validation_300s=FAIL"
    echo
    echo "## Minimal Unclosed Link"
    echo "- Core Gazebo/SLAM/Nav2 process set is not alive after launch; long validation is not meaningful."
  } >"${SUMMARY}"
  echo "${SUMMARY}"
  exit 0
fi

if [ "${manual_result}" = "PASS" ] || [ "${manual_result}" = "PARTIAL" ]; then
  GROUND_EXPLORE_DEBUG_LOG=1 bash "${ROOT}/scripts/run_m_explore.sh" >>"${LATEST}/planning_fix_validation_300s_samples.md" 2>&1 || true
  bash "${ROOT}/scripts/trace_explore_goal_flow.sh" >>"${LATEST}/planning_fix_validation_300s_samples.md" 2>&1 || true
else
  echo "manual goal did not pass; skipping explore trace startup dependency wait" >>"${LATEST}/planning_fix_validation_300s_samples.md"
  bash "${ROOT}/scripts/trace_explore_goal_flow.sh" >>"${LATEST}/planning_fix_validation_300s_samples.md" 2>&1 || true
fi

first_x=""
first_y=""
last_x=""
last_y=""
cmd_vel_nonzero_count=0
map_count=0
frontier_count=0
plan_count=0
core_fail_count=0

for i in $(seq 0 5 295); do
  t="$(topics)"
  {
    echo
    echo "## sample_${i}s"
    echo "date=$(date -Iseconds)"
    echo "core_gazebo=$(proc_alive "gazebo|gzserver|gzclient" && echo PASS || echo FAIL)"
    echo "core_slam=$(proc_alive "slam_toolbox" && echo PASS || echo FAIL)"
    echo "core_controller=$(proc_alive "controller_server" && echo PASS || echo FAIL)"
  } >>"${LATEST}/planning_fix_validation_300s_samples.md"
  if ! proc_alive "gazebo|gzserver|gzclient" || ! proc_alive "slam_toolbox" || ! proc_alive "controller_server"; then
    core_fail_count=$((core_fail_count + 1))
  fi
  if printf '%s\n' "${t}" | grep -Fxq /map; then map_count=$((map_count + 1)); fi
  if printf '%s\n' "${t}" | grep -Fxq /explore/frontiers; then frontier_count=$((frontier_count + 1)); fi
  if printf '%s\n' "${t}" | grep -Eq "^/plan$|/received_global_plan|/local_plan"; then plan_count=$((plan_count + 1)); fi
  if printf '%s\n' "${t}" | grep -Fxq /cmd_vel; then
    cmd="$(timeout 3 ros2 topic echo /cmd_vel --once 2>/dev/null || true)"
    if printf '%s\n' "${cmd}" | awk '/^[[:space:]]*(x|z):/{if ($2 > 0.0001 || $2 < -0.0001) found=1} END{exit(found?0:1)}'; then
      cmd_vel_nonzero_count=$((cmd_vel_nonzero_count + 1))
    fi
  fi
  if printf '%s\n' "${t}" | grep -Fxq /odom; then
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

explore_odom_moved_distance_m="0"
if [ -n "${first_x}" ] && [ -n "${last_x}" ]; then
  explore_odom_moved_distance_m="$(awk -v x1="${first_x}" -v y1="${first_y}" -v x2="${last_x}" -v y2="${last_y}" 'BEGIN{dx=x2-x1;dy=y2-y1;printf "%.3f", sqrt(dx*dx+dy*dy)}')"
fi

diag="${LATEST}/planning_chain_diagnosis.md"
manual="${LATEST}/nav2_manual_goal_test.md"
trace="${LATEST}/explore_goal_flow_trace.md"
getv() { local f="$1"; local k="$2"; grep -E "^${k}=" "${f}" 2>/dev/null | tail -1 | cut -d= -f2- || true; }

core_processes_alive="PASS"
[ "${core_fail_count}" -eq 0 ] || core_processes_alive="FAIL"
use_sim_time_consistent="$(getv "${diag}" use_sim_time_consistent)"
explore_costmap_topic_match="$(getv "${diag}" explore_costmap_topic_match)"
robot_base_frame_match="$(getv "${diag}" robot_base_frame_match)"
navigate_to_pose_action="$(getv "${diag}" navigate_to_pose_action)"
nav2_plan_seen="$(getv "${manual}" nav2_plan_seen)"
cmd_vel_nonzero_seen="$(getv "${manual}" cmd_vel_nonzero_seen)"
manual_odom="$(getv "${manual}" odom_moved_distance_m)"
explore_node="$(getv "${trace}" explore_node)"
frontier_generated="$(getv "${trace}" frontier_generated)"
explore_goal_sent="$(getv "${trace}" explore_goal_sent)"
explore_goal_accepted="$(getv "${trace}" explore_goal_accepted)"
explore_cmd_vel_nonzero_seen="FAIL"
[ "${cmd_vel_nonzero_count}" -gt 0 ] && explore_cmd_vel_nonzero_seen="PASS"

validation="FAIL"
if [ "${core_processes_alive}" = "PASS" ] && [ "${manual_result}" = "PASS" ] && [ "${frontier_generated}" = "PASS" ] && [ "${explore_goal_sent}" = "PASS" ] && [ "${explore_goal_accepted}" = "PASS" ] && [ "${explore_cmd_vel_nonzero_seen}" = "PASS" ]; then
  if awk -v d="${explore_odom_moved_distance_m}" 'BEGIN{exit(d>=0.3?0:1)}'; then
    validation="PASS"
  else
    validation="PARTIAL"
  fi
elif [ "${manual_result}" = "PASS" ] || [ "${manual_result}" = "PARTIAL" ] || [ "${frontier_generated}" = "PASS" ]; then
  validation="PARTIAL"
fi

{
  echo "# Ground Explore V4 Planning Fix Validation 300s Summary"
  echo
  echo "Generated: $(date -Iseconds)"
  echo "core_processes_alive=${core_processes_alive}"
  echo "use_sim_time_consistent=${use_sim_time_consistent:-FAIL}"
  echo "explore_costmap_topic_match=${explore_costmap_topic_match:-FAIL}"
  echo "robot_base_frame_match=${robot_base_frame_match:-FAIL}"
  echo "nav2_manual_goal_result=${manual_result:-FAIL}"
  echo "navigate_to_pose_action=${navigate_to_pose_action:-FAIL}"
  echo "nav2_plan_seen=${nav2_plan_seen:-FAIL}"
  echo "cmd_vel_nonzero_seen=${cmd_vel_nonzero_seen:-FAIL}"
  echo "manual_goal_odom_moved_distance_m=${manual_odom:-0}"
  echo "explore_node=${explore_node:-FAIL}"
  echo "frontier_generated=${frontier_generated:-FAIL}"
  echo "explore_goal_sent=${explore_goal_sent:-FAIL}"
  echo "explore_goal_accepted=${explore_goal_accepted:-FAIL}"
  echo "explore_cmd_vel_nonzero_seen=${explore_cmd_vel_nonzero_seen}"
  echo "explore_odom_moved_distance_m=${explore_odom_moved_distance_m}"
  echo "cmd_vel_nonzero_count=${cmd_vel_nonzero_count}"
  echo "map_message_presence_count=${map_count}"
  echo "frontier_message_presence_count=${frontier_count}"
  echo "plan_topic_presence_count=${plan_count}"
  echo "planning_fix_validation_300s=${validation}"
  echo
  echo "## Minimal Unclosed Link"
  if [ "${manual_result:-FAIL}" != "PASS" ]; then
    echo "- Nav2 manual goal baseline is not closed; do not diagnose explore_lite as primary yet."
  elif [ "${frontier_generated:-FAIL}" != "PASS" ]; then
    echo "- Nav2 baseline passed but frontier generation was not observed."
  elif [ "${explore_goal_sent:-FAIL}" != "PASS" ]; then
    echo "- Frontiers exist but explore_lite goal send was not observed."
  else
    echo "- See detailed traces for remaining partial criteria."
  fi
} >"${SUMMARY}"

echo "${SUMMARY}"
