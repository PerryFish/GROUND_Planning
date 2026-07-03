#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
RUN_DIR="${ROOT}/test-log/$(date +%Y%m%d_%H%M%S)_official_center_spawn_v4"
LATEST="${ROOT}/test-log/latest"
LAUNCH="${ROOT}/launch/tb3_simulation_center_spawn_v4.launch.py"
FINAL_SUMMARY="${RUN_DIR}/OFFICIAL_CENTER_SPAWN_V4_FINAL_SUMMARY.md"
PKG="${ROOT}/latest_official_center_spawn_v4_package.tar.gz"
STAGE_STATUS="${RUN_DIR}/summaries/official_center_spawn_v4_stage_status.md"
FINALIZED=0
INTERRUPTED=0

mkdir -p "${RUN_DIR}/logs" "${RUN_DIR}/summaries" "${RUN_DIR}/snapshots" "${RUN_DIR}/reports" "${RUN_DIR}/ros-log"
rm -f "${LATEST}"
ln -s "${RUN_DIR}" "${LATEST}"
echo "cd ${ROOT} && bash scripts/host_run_official_center_spawn_visual_explore_v4.sh" >"${RUN_DIR}/one_command.txt"
: >"${STAGE_STATUS}"

write_stage() {
  local stage="$1" status="$2" reason="${3:-}"
  {
    echo "stage=${stage}"
    echo "status=${status}"
    echo "timestamp=$(date -Is)"
    echo "reason=${reason}"
    echo
  } >>"${STAGE_STATUS}"
}
value() {
  local file="$1" key="$2" default="${3:-FAIL}" got
  got="$(grep -h "^${key}=" "${file}" 2>/dev/null | tail -1 | cut -d= -f2-)"
  [ -n "${got}" ] && echo "${got}" || echo "${default}"
}
topic_value() {
  local key="$1" default="${2:-FAIL}"
  local got
  got="$(grep -h "^${key}=" "${RUN_DIR}/snapshots"/snapshot_*.md "${RUN_DIR}/host_ros_graph_snapshot_final.md" 2>/dev/null | tail -1 | cut -d= -f2-)"
  [ -n "${got}" ] && echo "${got}" || echo "${default}"
}
has_log() {
  rg -qi -- "$1" "${RUN_DIR}/logs" "${RUN_DIR}/ros-log" 2>/dev/null
}
snapshot() {
  local stage="$1"
  GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" timeout 45 bash "${ROOT}/scripts/snapshot_host_ros_graph_final.sh" >"${RUN_DIR}/logs/snapshot_${stage}.log" 2>&1 || true
  cp "${RUN_DIR}/host_ros_graph_snapshot_final.md" "${RUN_DIR}/snapshots/snapshot_${stage}.md" 2>/dev/null || true
}
run_stage() {
  local stage="$1" max_seconds="$2" logfile="$3"
  shift 3
  write_stage "${stage}" STARTED "timeout=${max_seconds}s"
  "$@" >"${logfile}" 2>&1 &
  local pid="$!"
  echo "${pid}" >"${RUN_DIR}/${stage}.pid"
  write_stage "${stage}" RUNNING "pid=${pid}"
  local waited=0
  while kill -0 "${pid}" >/dev/null 2>&1; do
    if [ "${waited}" -ge "${max_seconds}" ]; then
      kill -TERM "${pid}" >/dev/null 2>&1 || true
      sleep 2
      kill -KILL "${pid}" >/dev/null 2>&1 || true
      write_stage "${stage}" FAIL "timeout"
      return 124
    fi
    sleep 2
    waited=$((waited + 2))
  done
  wait "${pid}" >/dev/null 2>&1 || true
  write_stage "${stage}" PASS "completed_or_returned"
}

robot_spawn_x="${GROUND_EXPLORE_ROBOT_X:-1.0}"
robot_spawn_y="${GROUND_EXPLORE_ROBOT_Y:-1.0}"
robot_spawn_z="${GROUND_EXPLORE_ROBOT_Z:-0.01}"
robot_spawn_yaw="${GROUND_EXPLORE_ROBOT_YAW:-0.0}"
center_spawn_launch_started=FAIL
core_ready=FAIL

write_final_summary() {
  local reason="${1:-UNKNOWN}"
  local analysis="${RUN_DIR}/official_center_spawn_v4_analysis.md"
  local rviz="${RUN_DIR}/rviz_only_v4_summary.md"
  local manual="${RUN_DIR}/manual_goal_v4_summary.md"
  local explore="${RUN_DIR}/explore_lite_v4_summary.md"

  local spawn_success robot_description_topic joint_states_topic scan_topic odom_topic tf_odom_base_footprint tf_base_footprint_base_link map_topic tf_map_odom tf_map_base nav2_lifecycle_active navigate_to_pose_action costmap_out_of_bounds
  spawn_success="$(value "${analysis}" spawn_success FAIL)"
  if has_log 'SpawnEntity: Successfully spawned entity \[turtlebot3_waffle\]'; then spawn_success=PASS; fi
  robot_description_topic="$(topic_value robot_description_topic FAIL)"
  joint_states_topic="$(topic_value joint_states_topic FAIL)"
  scan_topic="$(topic_value scan_topic FAIL)"
  odom_topic="$(topic_value odom_topic FAIL)"
  tf_odom_base_footprint="$(topic_value tf_odom_base_footprint FAIL)"
  tf_base_footprint_base_link="$(topic_value tf_base_footprint_base_link FAIL)"
  map_topic="$(topic_value map_topic FAIL)"
  tf_map_odom="$(topic_value tf_map_odom FAIL)"
  tf_map_base="$(topic_value tf_map_base FAIL)"
  nav2_lifecycle_active="$(topic_value nav2_lifecycle_active FAIL)"
  navigate_to_pose_action="$(topic_value navigate_to_pose_action FAIL)"
  costmap_out_of_bounds="$(value "${analysis}" costmap_out_of_bounds NO)"
  if has_log 'Robot is out of bounds of the costmap|Sensor origin .*out of map bounds'; then costmap_out_of_bounds=YES; fi

  if [ "${spawn_success}" = "PASS" ] &&
     [ "${robot_description_topic}" = "PASS" ] &&
     [ "${joint_states_topic}" = "PASS" ] &&
     [ "${scan_topic}" = "PASS" ] &&
     [ "${odom_topic}" = "PASS" ] &&
     [ "${tf_odom_base_footprint}" = "PASS" ] &&
     [ "${tf_base_footprint_base_link}" = "PASS" ] &&
     [ "${map_topic}" = "PASS" ] &&
     [ "${tf_map_base}" = "PASS" ] &&
     [ "${nav2_lifecycle_active}" = "PASS" ] &&
     [ "${navigate_to_pose_action}" = "PASS" ] &&
     [ "${costmap_out_of_bounds}" = "NO" ]; then
    core_ready=PASS
  else
    core_ready=FAIL
  fi

  local manual_goal_result explore_lite_result current_smallest_blocker recommended_next_fix
  manual_goal_result="$(value "${manual}" manual_goal_v4 NOT_RUN)"
  explore_lite_result="$(value "${explore}" explore_lite_v4 NOT_RUN)"
  current_smallest_blocker="No blocker: ready for longer validation."
  recommended_next_fix=RUN_LONG_VALIDATION
  if [ "${center_spawn_launch_started}" != "PASS" ]; then
    current_smallest_blocker="Local official center-spawn launch did not start."
    recommended_next_fix=FIX_CENTER_LAUNCH
  elif [ "${spawn_success}" != "PASS" ]; then
    current_smallest_blocker="TurtleBot3 spawn success was not observed in logs."
    recommended_next_fix=FIX_SPAWN
  elif [ "${tf_odom_base_footprint}" != "PASS" ] || [ "${tf_base_footprint_base_link}" != "PASS" ]; then
    current_smallest_blocker="Base TF chain is incomplete."
    recommended_next_fix=FIX_TF
  elif [ "${map_topic}" != "PASS" ] || [ "${tf_map_base}" != "PASS" ]; then
    current_smallest_blocker="Map or map-to-base TF is incomplete."
    recommended_next_fix=FIX_MAP
  elif [ "${costmap_out_of_bounds}" = "YES" ]; then
    current_smallest_blocker="SPAWN_POSE_OR_COSTMAP_BOUNDS_ERROR robot_x=${robot_spawn_x} robot_y=${robot_spawn_y}."
    recommended_next_fix=FIX_COSTMAP
  elif [ "${nav2_lifecycle_active}" != "PASS" ] || [ "${navigate_to_pose_action}" != "PASS" ]; then
    current_smallest_blocker="Nav2 is not active or NavigateToPose is missing."
    recommended_next_fix=FIX_NAV2
  elif [ "${manual_goal_result}" != "PASS" ]; then
    current_smallest_blocker="$(value "${manual}" root_cause "Manual goal did not pass.")"
    recommended_next_fix=FIX_MANUAL_GOAL
  elif [ "${explore_lite_result}" != "PASS" ]; then
    current_smallest_blocker="$(value "${explore}" root_cause "explore_lite did not pass.")"
    recommended_next_fix=FIX_EXPLORE
  fi

  cat >"${FINAL_SUMMARY}" <<EOF
# Official Center Spawn V4 Final Summary

Generated: $(date -Is)
run_dir=${RUN_DIR}
finalizer_reason=${reason}
interrupted=$([ "${INTERRUPTED}" = "1" ] && echo YES || echo NO)
robot_spawn_x=${robot_spawn_x}
robot_spawn_y=${robot_spawn_y}
center_spawn_launch_started=${center_spawn_launch_started}
spawn_success=${spawn_success}
robot_description_topic=${robot_description_topic}
joint_states_topic=${joint_states_topic}
scan_topic=${scan_topic}
odom_topic=${odom_topic}
tf_odom_base_footprint=${tf_odom_base_footprint}
tf_base_footprint_base_link=${tf_base_footprint_base_link}
map_topic=${map_topic}
tf_map_odom=${tf_map_odom}
tf_map_base=${tf_map_base}
costmap_out_of_bounds=${costmap_out_of_bounds}
nav2_lifecycle_active=${nav2_lifecycle_active}
navigate_to_pose_action=${navigate_to_pose_action}
core_ready=${core_ready}
rviz_started=$(value "${rviz}" rviz_started NOT_RUN)
manual_goal_result=${manual_goal_result}
manual_goal_accepted=$(value "${manual}" manual_goal_accepted NOT_RUN)
nav2_plan_seen=$(value "${manual}" nav2_plan_seen NOT_RUN)
cmd_vel_nonzero_seen=$(value "${manual}" cmd_vel_nonzero_seen NOT_RUN)
odom_moved_distance_m=$(value "${manual}" odom_moved_distance_m NOT_RUN)
explore_lite_result=${explore_lite_result}
frontier_generated=$(value "${explore}" frontier_generated NOT_RUN)
explore_goal_sent=$(value "${explore}" explore_goal_sent NOT_RUN)
explore_goal_accepted=$(value "${explore}" explore_goal_accepted NOT_RUN)
explore_odom_moved_distance_m=$(value "${explore}" odom_moved_distance_m NOT_RUN)
current_smallest_blocker=${current_smallest_blocker}
recommended_next_fix=${recommended_next_fix}
package_path=${PKG}
EOF
}

finalize() {
  local reason="${1:-UNKNOWN}"
  if [ "${FINALIZED}" = "1" ]; then return 0; fi
  FINALIZED=1
  GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/analyze_official_center_spawn_v4_result.sh" "${RUN_DIR}" >"${RUN_DIR}/logs/analyze_official_center_spawn_v4_result.log" 2>&1 || true
  write_final_summary "${reason}"
  GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/export_official_center_spawn_v4_package.sh" "${RUN_DIR}" >"${RUN_DIR}/logs/export_official_center_spawn_v4_package.log" 2>&1 || true
}

trap 'INTERRUPTED=1; finalize INTERRUPTED; exit 130' INT
trap 'finalize TERMINATED; exit 143' TERM
trap 'finalize EXIT' EXIT

write_stage pipeline STARTED "run_dir=${RUN_DIR}"
source "${ROOT}/scripts/env_ground_explore_host_final.sh" >"${RUN_DIR}/logs/env_v4.log" 2>&1 || true
export HOME="/home/nuaa"
export ROS_LOG_DIR="${RUN_DIR}/ros-log"

run_stage stop_ground_explore_host_processes 45 "${RUN_DIR}/logs/stop_v4.log" bash "${ROOT}/scripts/stop_ground_explore_host_processes.sh" || true

if [ -r "${LAUNCH}" ]; then
  ros2 launch "${LAUNCH}" slam:=True headless:=False use_rviz:=False robot_x:="${robot_spawn_x}" robot_y:="${robot_spawn_y}" robot_z:="${robot_spawn_z}" robot_yaw:="${robot_spawn_yaw}" >"${RUN_DIR}/logs/center_spawn_core_v4.log" 2>&1 &
  CORE_PID="$!"
  echo "${CORE_PID}" >"${RUN_DIR}/center_spawn_core_v4.pid"
  center_spawn_launch_started=PASS
  write_stage center_spawn_core_v4 RUNNING "pid=${CORE_PID}"
else
  write_stage center_spawn_core_v4 FAIL "launch_missing"
fi

if [ "${center_spawn_launch_started}" = "PASS" ]; then
  for i in $(seq 1 18); do
    sleep 10
    stage="$(printf 'core_%02d' "${i}")"
    snapshot "${stage}"
    GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/analyze_official_center_spawn_v4_result.sh" "${RUN_DIR}" >"${RUN_DIR}/logs/analyze_${stage}.log" 2>&1 || true
    write_final_summary "RUNNING"
    if grep -q '^core_ready=PASS' "${FINAL_SUMMARY}" 2>/dev/null; then
      write_stage core_wait PASS "ready_at=${stage}"
      break
    fi
    write_stage core_wait RUNNING "snapshot=${stage}"
  done
fi

if grep -q '^core_ready=PASS' "${FINAL_SUMMARY}" 2>/dev/null; then
  run_stage rviz_only_v4 75 "${RUN_DIR}/logs/rviz_only_v4_stdout.log" env GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/host_run_rviz_only_v4.sh" || true
  run_stage manual_goal_v4 150 "${RUN_DIR}/logs/manual_goal_v4_stdout.log" env GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/host_run_manual_goal_v4.sh" || true
else
  cat >"${RUN_DIR}/rviz_only_v4_summary.md" <<EOF
rviz_started=NOT_RUN
rviz_only_v4=NOT_RUN
root_cause=Core not ready.
EOF
  cat >"${RUN_DIR}/manual_goal_v4_summary.md" <<EOF
manual_goal_v4=NOT_RUN
manual_goal_accepted=NOT_RUN
nav2_plan_seen=NOT_RUN
cmd_vel_nonzero_seen=NOT_RUN
odom_moved_distance_m=NOT_RUN
root_cause=Core not ready.
EOF
fi

manual_result="$(value "${RUN_DIR}/manual_goal_v4_summary.md" manual_goal_v4 NOT_RUN)"
if [ "${manual_result}" = "PASS" ]; then
  run_stage explore_lite_v4 260 "${RUN_DIR}/logs/explore_lite_v4_stdout.log" env GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/host_run_explore_lite_v4.sh" || true
else
  cat >"${RUN_DIR}/explore_lite_v4_summary.md" <<EOF
explore_lite_v4=NOT_RUN
frontier_generated=NOT_RUN
explore_goal_sent=NOT_RUN
explore_goal_accepted=NOT_RUN
odom_moved_distance_m=NOT_RUN
root_cause=Manual goal did not pass.
EOF
fi

write_stage pipeline PASS "normal_tail_reached"
finalize NORMAL
cat "${FINAL_SUMMARY}" 2>/dev/null || true
