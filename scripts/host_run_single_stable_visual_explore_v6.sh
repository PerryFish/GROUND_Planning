#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
RUN_DIR="${ROOT}/test-log/$(date +%Y%m%d_%H%M%S)_single_stable_visual_explore_v6"
LATEST="${ROOT}/test-log/latest"
FINAL_SUMMARY="${RUN_DIR}/SINGLE_STABLE_VISUAL_EXPLORE_V6_FINAL_SUMMARY.md"
PKG="${ROOT}/latest_single_stable_visual_explore_v6_package.tar.gz"
STAGE_STATUS="${RUN_DIR}/summaries/single_stable_visual_explore_v6_stage_status.md"
LAUNCH="${ROOT}/launch/tb3_simulation_center_spawn_v4.launch.py"

FINALIZED=0
INTERRUPTED=0
ABORT_REQUESTED=0
RSP_REPAIR_STARTED=NO
declare -a CHILD_PIDS=()

mkdir -p "${RUN_DIR}/logs" "${RUN_DIR}/summaries" "${RUN_DIR}/snapshots" "${RUN_DIR}/ros-log"
rm -f "${LATEST}"
ln -s "${RUN_DIR}" "${LATEST}"
echo "cd ${ROOT} && bash scripts/host_run_single_stable_visual_explore_v6.sh" >"${RUN_DIR}/one_command.txt"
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

getv() {
  local file="$1" key="$2" default="${3:-FAIL}" got
  got="$(grep -h "^${key}=" "${file}" 2>/dev/null | tail -1 | cut -d= -f2-)"
  [ -n "${got}" ] && echo "${got}" || echo "${default}"
}

snapv() { getv "${RUN_DIR}/host_ros_graph_snapshot_final.md" "$1" "${2:-FAIL}"; }
tfv() { getv "${RUN_DIR}/tf_frame_discovery_v5_summary.md" "$1" "${2:-FAIL}"; }
posev() { getv "${RUN_DIR}/tb3_pose_stability_v5_summary.md" "$1" "${2:-UNKNOWN}"; }
analysisv() { getv "${RUN_DIR}/official_center_spawn_v4_analysis.md" "$1" "${2:-UNKNOWN}"; }

record_child() {
  local pid="$1"
  [ -n "${pid}" ] || return 0
  CHILD_PIDS+=("${pid}")
}

cleanup_children() {
  local pid
  for pid in "${CHILD_PIDS[@]:-}"; do
    kill -TERM "${pid}" >/dev/null 2>&1 || true
  done
  sleep 2
  for pid in "${CHILD_PIDS[@]:-}"; do
    if kill -0 "${pid}" >/dev/null 2>&1; then
      kill -KILL "${pid}" >/dev/null 2>&1 || true
    fi
  done
  GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/emergency_stop_ground_explore_v4.sh" >"${RUN_DIR}/logs/single_stable_v6_emergency_stop.log" 2>&1 || true
}

run_stage() {
  local stage="$1" max_seconds="$2" logfile="$3"
  shift 3
  write_stage "${stage}" STARTED "timeout=${max_seconds}s"
  "$@" >"${logfile}" 2>&1 &
  local pid="$!"
  record_child "${pid}"
  echo "${pid}" >"${RUN_DIR}/${stage}.pid"
  write_stage "${stage}" RUNNING "pid=${pid}"
  local waited=0
  while kill -0 "${pid}" >/dev/null 2>&1; do
    if [ "${ABORT_REQUESTED}" = "1" ]; then
      kill -TERM "${pid}" >/dev/null 2>&1 || true
      write_stage "${stage}" FAIL "abort_requested"
      return 130
    fi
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

collect_snapshot() {
  local idx="$1"
  GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" timeout 45 bash "${ROOT}/scripts/snapshot_host_ros_graph_final.sh" >"${RUN_DIR}/logs/single_stable_snapshot_${idx}.log" 2>&1 || true
  cp "${RUN_DIR}/host_ros_graph_snapshot_final.md" "${RUN_DIR}/snapshots/snapshot_${idx}.md" 2>/dev/null || true
  GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/analyze_official_center_spawn_v4_result.sh" "${RUN_DIR}" >"${RUN_DIR}/logs/single_stable_analysis_${idx}.log" 2>&1 || true
  GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/check_gazebo_tb3_pose_stability_v5.sh" >"${RUN_DIR}/logs/single_stable_pose_${idx}.log" 2>&1 || true
  GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/discover_tb3_tf_frames_v5.sh" >"${RUN_DIR}/logs/single_stable_tf_${idx}.log" 2>&1 || true
}

spawn_evidence_value() {
  local spawn analysis_scan analysis_odom analysis_joint snap_scan snap_odom snap_joint
  spawn="$(analysisv spawn_success FAIL)"
  analysis_scan="$(analysisv scan_runtime FAIL)"
  analysis_odom="$(analysisv odom_runtime FAIL)"
  analysis_joint="$(analysisv joint_states_runtime FAIL)"
  snap_scan="$(snapv scan_topic FAIL)"
  snap_odom="$(snapv odom_topic FAIL)"
  snap_joint="$(snapv joint_states_topic FAIL)"
  if [ "${spawn}" = "PASS" ] || { [ "${analysis_scan}" = "PASS" ] && [ "${analysis_odom}" = "PASS" ]; } || { [ "${snap_scan}" = "PASS" ] && [ "${snap_odom}" = "PASS" ] && [ "${snap_joint}" = "PASS" ]; }; then
    echo PASS
  else
    echo FAIL
  fi
}

pose_stability_value() {
  local pose spawn scan odom odom_tf_log
  pose="$(posev tb3_pose_stable UNKNOWN)"
  spawn="$(spawn_evidence_value)"
  scan="$(snapv scan_topic FAIL)"
  odom="$(snapv odom_topic FAIL)"
  odom_tf_log="$(analysisv log_odom_tf_published NO)"
  if [ "${pose}" = "UNKNOWN" ] && [ "${spawn}" = "PASS" ] && [ "${scan}" = "PASS" ] && [ "${odom}" = "PASS" ] && [ "${odom_tf_log}" = "YES" ]; then
    echo UNKNOWN_NON_BLOCKING
  else
    echo "${pose}"
  fi
}

selected_frame_value() {
  local frame odom_bf odom_bl map_odom
  frame="$(tfv selected_robot_base_frame NONE)"
  if [ "${frame}" != "NONE" ]; then echo "${frame}"; return 0; fi
  odom_bf="$(tfv odom_base_footprint_tf FAIL)"
  odom_bl="$(tfv odom_base_link_tf FAIL)"
  map_odom="$(tfv map_odom_tf FAIL)"
  if [ "${map_odom}" = "PASS" ] && [ "${odom_bf}" = "PASS" ]; then echo base_footprint; return 0; fi
  if [ "${map_odom}" = "PASS" ] && [ "${odom_bl}" = "PASS" ]; then echo base_link; return 0; fi
  echo NONE
}

tf_map_base_value() {
  local frame="$1" map_frame_tf odom_frame_tf map_odom
  if [ "${frame}" = "base_footprint" ]; then
    map_frame_tf="$(tfv map_base_footprint_tf FAIL)"
    odom_frame_tf="$(tfv odom_base_footprint_tf FAIL)"
  elif [ "${frame}" = "base_link" ]; then
    map_frame_tf="$(tfv map_base_link_tf FAIL)"
    odom_frame_tf="$(tfv odom_base_link_tf FAIL)"
  else
    echo FAIL
    return 0
  fi
  map_odom="$(tfv map_odom_tf FAIL)"
  if [ "${map_frame_tf}" = "PASS" ] || { [ "${map_odom}" = "PASS" ] && [ "${odom_frame_tf}" = "PASS" ]; }; then
    echo PASS
  else
    echo FAIL
  fi
}

core_ready_now() {
  local frame pose spawn scan odom map nav2 navigate costmap tf_map_base
  frame="$(selected_frame_value)"
  pose="$(pose_stability_value)"
  spawn="$(spawn_evidence_value)"
  scan="$(snapv scan_topic FAIL)"
  odom="$(snapv odom_topic FAIL)"
  map="$(snapv map_topic FAIL)"
  nav2="$(snapv nav2_lifecycle_active FAIL)"
  navigate="$(snapv navigate_to_pose_action FAIL)"
  costmap="$(analysisv costmap_out_of_bounds NO)"
  tf_map_base="$(tf_map_base_value "${frame}")"
  [ "${spawn}" = "PASS" ] &&
    [ "${scan}" = "PASS" ] &&
    [ "${odom}" = "PASS" ] &&
    [ "${frame}" != "NONE" ] &&
    [ "${tf_map_base}" = "PASS" ] &&
    [ "${map}" = "PASS" ] &&
    [ "${nav2}" = "PASS" ] &&
    [ "${navigate}" = "PASS" ] &&
    [ "${costmap}" = "NO" ] &&
    [ "${pose}" != "FAIL" ]
}

maybe_rsp_repair() {
  if [ "${RSP_REPAIR_STARTED}" = "YES" ]; then return 0; fi
  if [ "$(snapv robot_description_topic FAIL)" = "PASS" ] && [ "$(tfv base_footprint_base_link_tf FAIL)" = "FAIL" ] && [ -r "${ROOT}/launch/robot_state_publisher_tb3_waffle_v3.launch.py" ]; then
    ros2 launch "${ROOT}/launch/robot_state_publisher_tb3_waffle_v3.launch.py" >"${RUN_DIR}/logs/rsp_static_body_repair_v6.log" 2>&1 &
    rsp_pid="$!"
    record_child "${rsp_pid}"
    echo "${rsp_pid}" >"${RUN_DIR}/rsp_static_body_repair_v6.pid"
    RSP_REPAIR_STARTED=YES
    write_stage rsp_static_body_repair RUNNING "pid=${rsp_pid}"
  fi
}

write_final_summary() {
  local reason="${1:-UNKNOWN}"
  local frame pose spawn tf_map_base current recommended manual explore rviz
  frame="$(selected_frame_value)"
  pose="$(pose_stability_value)"
  spawn="$(spawn_evidence_value)"
  tf_map_base="$(tf_map_base_value "${frame}")"
  rviz="${RUN_DIR}/rviz_only_v4_summary.md"
  manual="${RUN_DIR}/manual_goal_v4_summary.md"
  explore="${RUN_DIR}/explore_lite_v4_summary.md"

  current="No blocker: ready for longer validation."
  recommended=RUN_LONG_VALIDATION
  if [ "${ABORT_REQUESTED}" = "1" ]; then
    current="Run was interrupted; emergency stop was requested."
    recommended=EMERGENCY_STOP
  elif [ "${spawn}" != "PASS" ]; then
    current="TurtleBot3 runtime spawn evidence is not confirmed."
    recommended=FIX_SPAWN
  elif [ "${pose}" = "FAIL" ]; then
    current="$(posev root_cause "TurtleBot3 pose is unstable.")"
    recommended=FIX_SPAWN
  elif [ "${frame}" = "NONE" ]; then
    current="Robot base frame could not be selected from TF."
    recommended=FIX_TF_WAIT
  elif [ "$(snapv map_topic FAIL)" != "PASS" ]; then
    current="SLAM map did not become available."
    recommended=FIX_SLAM
  elif [ "$(snapv nav2_lifecycle_active FAIL)" != "PASS" ] || [ "$(snapv navigate_to_pose_action FAIL)" != "PASS" ]; then
    current="Nav2 lifecycle or NavigateToPose action is not ready."
    recommended=FIX_NAV2
  elif [ "$(getv "${manual}" manual_goal_v4 NOT_RUN)" != "PASS" ]; then
    current="$(getv "${manual}" root_cause "Manual goal did not pass.")"
    recommended=FIX_MANUAL_GOAL
  elif [ "$(getv "${explore}" explore_lite_v4 NOT_RUN)" != "PASS" ]; then
    current="$(getv "${explore}" root_cause "explore_lite did not pass.")"
    recommended=FIX_EXPLORE
  fi

  cat >"${FINAL_SUMMARY}" <<EOF
# Single Stable Visual Explore V6 Final Summary

Generated: $(date -Is)
run_dir=${RUN_DIR}
finalizer_reason=${reason}
interrupted=$([ "${INTERRUPTED}" = "1" ] && echo YES || echo NO)
robot_spawn_x=${ROBOT_X:-0.0}
robot_spawn_y=${ROBOT_Y:-0.0}
robot_spawn_z=${ROBOT_Z:-0.05}
core_launch_started=$(if [ -s "${RUN_DIR}/single_stable_core_v6.pid" ]; then echo PASS; else echo FAIL; fi)
spawn_evidence=${spawn}
log_spawn_success=$(analysisv log_spawn_success NO)
log_odom_tf_published=$(analysisv log_odom_tf_published NO)
robot_description_topic=$(snapv robot_description_topic FAIL)
joint_states_topic=$(snapv joint_states_topic FAIL)
scan_topic=$(snapv scan_topic FAIL)
odom_topic=$(snapv odom_topic FAIL)
selected_robot_base_frame=${frame}
tf_odom_base_footprint=$(tfv odom_base_footprint_tf FAIL)
tf_odom_base_link=$(tfv odom_base_link_tf FAIL)
tf_base_footprint_base_link=$(tfv base_footprint_base_link_tf FAIL)
map_topic=$(snapv map_topic FAIL)
tf_map_odom=$(tfv map_odom_tf FAIL)
tf_map_base=${tf_map_base}
pose_stability=${pose}
costmap_out_of_bounds=$(analysisv costmap_out_of_bounds NO)
nav2_lifecycle_active=$(snapv nav2_lifecycle_active FAIL)
navigate_to_pose_action=$(snapv navigate_to_pose_action FAIL)
core_ready=$(core_ready_now && echo PASS || echo FAIL)
rviz_started=$(getv "${rviz}" rviz_started NOT_RUN)
manual_goal_result=$(getv "${manual}" manual_goal_v4 NOT_RUN)
manual_goal_accepted=$(getv "${manual}" manual_goal_accepted NOT_RUN)
nav2_plan_seen=$(getv "${manual}" nav2_plan_seen NOT_RUN)
cmd_vel_nonzero_seen=$(getv "${manual}" cmd_vel_nonzero_seen NOT_RUN)
odom_moved_distance_m=$(getv "${manual}" odom_moved_distance_m NOT_RUN)
explore_lite_result=$(getv "${explore}" explore_lite_v4 NOT_RUN)
frontier_generated=$(getv "${explore}" frontier_generated NOT_RUN)
explore_goal_sent=$(getv "${explore}" explore_goal_sent NOT_RUN)
explore_goal_accepted=$(getv "${explore}" explore_goal_accepted NOT_RUN)
explore_odom_moved_distance_m=$(getv "${explore}" odom_moved_distance_m NOT_RUN)
current_smallest_blocker=${current}
recommended_next_fix=${recommended}
package_path=${PKG}
EOF
}

finalize() {
  local reason="${1:-UNKNOWN}"
  if [ "${FINALIZED}" = "1" ]; then return 0; fi
  FINALIZED=1
  write_final_summary "${reason}"
  GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/analyze_single_stable_visual_explore_v6.sh" "${RUN_DIR}" >"${RUN_DIR}/logs/analyze_single_stable_visual_explore_v6.log" 2>&1 || true
  GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/export_single_stable_visual_explore_v6_package.sh" "${RUN_DIR}" >"${RUN_DIR}/logs/export_single_stable_visual_explore_v6_package.log" 2>&1 || true
}

trap 'ABORT_REQUESTED=1; INTERRUPTED=1; cleanup_children; finalize INTERRUPTED; exit 130' INT
trap 'ABORT_REQUESTED=1; cleanup_children; finalize TERMINATED; exit 143' TERM
trap 'finalize EXIT' EXIT

write_stage pipeline STARTED "run_dir=${RUN_DIR}"
GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/emergency_stop_ground_explore_v4.sh" >"${RUN_DIR}/logs/preflight_emergency_stop.log" 2>&1 || true

# shellcheck disable=SC1091
source "${ROOT}/scripts/env_ground_explore_host_final.sh" >"${RUN_DIR}/logs/single_stable_env.log" 2>&1 || true
export HOME="/home/nuaa"
export ROS_LOG_DIR="${RUN_DIR}/ros-log"

ROBOT_X="${GROUND_EXPLORE_ROBOT_X:-0.0}"
ROBOT_Y="${GROUND_EXPLORE_ROBOT_Y:-0.0}"
ROBOT_Z="${GROUND_EXPLORE_ROBOT_Z:-0.05}"
ROBOT_YAW="${GROUND_EXPLORE_ROBOT_YAW:-0.0}"

write_stage core_launch STARTED "x=${ROBOT_X},y=${ROBOT_Y},z=${ROBOT_Z},yaw=${ROBOT_YAW}"
ros2 launch "${LAUNCH}" \
  slam:=True headless:=False use_rviz:=False \
  robot_x:="${ROBOT_X}" robot_y:="${ROBOT_Y}" robot_z:="${ROBOT_Z}" robot_yaw:="${ROBOT_YAW}" \
  >"${RUN_DIR}/logs/single_stable_core_v6.log" 2>&1 &
CORE_PID="$!"
record_child "${CORE_PID}"
echo "${CORE_PID}" >"${RUN_DIR}/single_stable_core_v6.pid"
write_stage core_launch RUNNING "pid=${CORE_PID}"

max_iterations=18
for i in $(seq 1 "${max_iterations}"); do
  [ "${ABORT_REQUESTED}" = "1" ] && break
  sleep 10
  collect_snapshot "${i}"
  maybe_rsp_repair
  if core_ready_now; then
    write_stage core_wait PASS "ready_at_${i}0s"
    break
  fi
done

if ! core_ready_now && [ "$(snapv odom_topic FAIL)" = "PASS" ] && [ "$(analysisv log_odom_tf_published NO)" = "YES" ]; then
  write_stage core_wait RUNNING "odom_tf_log_seen_extending_to_240s"
  for i in 19 20 21 22 23 24; do
    [ "${ABORT_REQUESTED}" = "1" ] && break
    sleep 10
    collect_snapshot "${i}"
    maybe_rsp_repair
    if core_ready_now; then
      write_stage core_wait PASS "ready_at_${i}0s"
      break
    fi
  done
fi

if core_ready_now; then
  run_stage rviz_only_v6 75 "${RUN_DIR}/logs/rviz_only_v6_stdout.log" env GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/host_run_rviz_only_v4.sh" || true
  run_stage manual_goal_v6 150 "${RUN_DIR}/logs/manual_goal_v6_stdout.log" env GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/host_run_manual_goal_v4.sh" || true
  manual_result="$(getv "${RUN_DIR}/manual_goal_v4_summary.md" manual_goal_v4 NOT_RUN)"
  if [ "${manual_result}" = "PASS" ]; then
    run_stage explore_lite_v6 260 "${RUN_DIR}/logs/explore_lite_v6_stdout.log" env GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/host_run_explore_lite_v4.sh" || true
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
else
  write_stage core_wait FAIL "core_ready_not_reached"
  cat >"${RUN_DIR}/rviz_only_v4_summary.md" <<EOF
rviz_started=NOT_RUN
rviz_only_v4=NOT_RUN
EOF
  cat >"${RUN_DIR}/manual_goal_v4_summary.md" <<EOF
manual_goal_v4=NOT_RUN
manual_goal_accepted=NOT_RUN
nav2_plan_seen=NOT_RUN
cmd_vel_nonzero_seen=NOT_RUN
odom_moved_distance_m=NOT_RUN
root_cause=Single stable core did not become ready.
EOF
  cat >"${RUN_DIR}/explore_lite_v4_summary.md" <<EOF
explore_lite_v4=NOT_RUN
frontier_generated=NOT_RUN
explore_goal_sent=NOT_RUN
explore_goal_accepted=NOT_RUN
odom_moved_distance_m=NOT_RUN
root_cause=Single stable core did not become ready.
EOF
fi

write_stage pipeline PASS "normal_tail_reached"
finalize NORMAL
cat "${FINAL_SUMMARY}" 2>/dev/null || true
