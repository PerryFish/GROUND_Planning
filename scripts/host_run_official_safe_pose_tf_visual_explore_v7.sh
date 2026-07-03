#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
RUN_DIR="${ROOT}/test-log/$(date +%Y%m%d_%H%M%S)_official_safe_pose_tf_visual_explore_v7"
LATEST="${ROOT}/test-log/latest"
FINAL_SUMMARY="${RUN_DIR}/OFFICIAL_SAFE_POSE_TF_VISUAL_EXPLORE_V7_FINAL_SUMMARY.md"
PKG="${ROOT}/latest_official_safe_pose_tf_visual_explore_v7_package.tar.gz"
STAGE_STATUS="${RUN_DIR}/summaries/official_safe_pose_tf_visual_explore_v7_stage_status.md"
LAUNCH="${ROOT}/launch/tb3_simulation_center_spawn_v4.launch.py"

FINALIZED=0
INTERRUPTED=0
ABORT_REQUESTED=0
RVIZ_ATTEMPTED=NO
BODY_STATIC_TF_REPAIR=NO
declare -a CHILD_PIDS=()

mkdir -p "${RUN_DIR}/logs" "${RUN_DIR}/summaries" "${RUN_DIR}/snapshots" "${RUN_DIR}/ros-log"
rm -f "${LATEST}"
ln -s "${RUN_DIR}" "${LATEST}"
echo "cd ${ROOT} && bash scripts/host_run_official_safe_pose_tf_visual_explore_v7.sh" >"${RUN_DIR}/one_command.txt"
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
tfv() { getv "${RUN_DIR}/tf_frame_discovery_v7_summary.md" "$1" "${2:-FAIL}"; }
posev() { getv "${RUN_DIR}/tb3_pose_stability_v5_summary.md" "$1" "${2:-UNKNOWN}"; }
analysisv() { getv "${RUN_DIR}/official_center_spawn_v4_analysis.md" "$1" "${2:-UNKNOWN}"; }
repairv() { getv "${RUN_DIR}/repair_robot_body_static_tf_v7_summary.md" "$1" "${2:-NO}"; }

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
  GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/emergency_stop_ground_explore_v4.sh" >"${RUN_DIR}/logs/official_safe_pose_v7_emergency_stop.log" 2>&1 || true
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
  GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" timeout 45 bash "${ROOT}/scripts/snapshot_host_ros_graph_final.sh" >"${RUN_DIR}/logs/v7_snapshot_${idx}.log" 2>&1 || true
  cp "${RUN_DIR}/host_ros_graph_snapshot_final.md" "${RUN_DIR}/snapshots/snapshot_${idx}.md" 2>/dev/null || true
  GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/analyze_official_center_spawn_v4_result.sh" "${RUN_DIR}" >"${RUN_DIR}/logs/v7_analysis_${idx}.log" 2>&1 || true
  GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/check_gazebo_tb3_pose_stability_v5.sh" >"${RUN_DIR}/logs/v7_pose_${idx}.log" 2>&1 || true
}

run_tf_discovery() {
  local idx="$1"
  GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/discover_tb3_tf_frames_v7.sh" >"${RUN_DIR}/logs/v7_tf_discovery_${idx}.log" 2>&1 || true
}

spawn_evidence_value() {
  local spawn analysis_scan analysis_odom snap_scan snap_odom snap_joint
  spawn="$(analysisv spawn_success FAIL)"
  analysis_scan="$(analysisv scan_runtime FAIL)"
  analysis_odom="$(analysisv odom_runtime FAIL)"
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
  local pose visual
  pose="$(posev tb3_pose_stable UNKNOWN)"
  visual="${GROUND_EXPLORE_VISUAL_FLIP_REPORTED:-1}"
  if [ "${pose}" = "UNKNOWN" ] && [ "${visual}" = "1" ]; then
    echo UNKNOWN_VISUAL_REPORTED
  else
    echo "${pose}"
  fi
}

selected_frame_value() { tfv selected_robot_base_frame NONE; }
tf_chain_ready_value() { tfv tf_chain_ready FAIL; }

rviz_gate_ready() {
  [ "${GROUND_EXPLORE_FORCE_RVIZ:-0}" = "1" ] && return 0
  { [ "$(snapv map_topic FAIL)" = "PASS" ] && [ "$(snapv robot_description_topic FAIL)" = "PASS" ]; } && return 0
  { [ "$(snapv scan_topic FAIL)" = "PASS" ] && [ "$(snapv odom_topic FAIL)" = "PASS" ]; } && return 0
  return 1
}

manual_gate_ready() {
  local frame pose tf_ready
  frame="$(selected_frame_value)"
  pose="$(pose_stability_value)"
  tf_ready="$(tf_chain_ready_value)"
  [ "${frame}" != "NONE" ] &&
    { [ "${tf_ready}" = "PASS" ] || [ "${tf_ready}" = "PARTIAL" ]; } &&
    [ "$(snapv map_topic FAIL)" = "PASS" ] &&
    [ "$(snapv odom_topic FAIL)" = "PASS" ] &&
    [ "$(snapv scan_topic FAIL)" = "PASS" ] &&
    [ "$(snapv nav2_lifecycle_active FAIL)" = "PASS" ] &&
    [ "$(snapv navigate_to_pose_action FAIL)" = "PASS" ] &&
    [ "$(analysisv costmap_out_of_bounds NO)" = "NO" ] &&
    [ "${pose}" != "FAIL" ]
}

manual_success_enough_for_explore() {
  local manual plan cmd dist
  manual="$(getv "${RUN_DIR}/manual_goal_v4_summary.md" manual_goal_v4 NOT_RUN)"
  plan="$(getv "${RUN_DIR}/manual_goal_v4_summary.md" nav2_plan_seen FAIL)"
  cmd="$(getv "${RUN_DIR}/manual_goal_v4_summary.md" cmd_vel_nonzero_seen FAIL)"
  dist="$(getv "${RUN_DIR}/manual_goal_v4_summary.md" odom_moved_distance_m 0)"
  [ "${manual}" = "PASS" ] && return 0
  [ "${plan}" = "PASS" ] && [ "${cmd}" = "PASS" ] && awk -v d="${dist}" 'BEGIN {exit !(d >= 0.05)}'
}

maybe_repair_body_tf() {
  if [ "${BODY_STATIC_TF_REPAIR}" = "YES" ]; then return 0; fi
  if [ "$(tfv tf_root_cause UNKNOWN)" = "BASE_STATIC_TF_MISSING" ]; then
    GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/repair_robot_body_static_tf_v7.sh" >"${RUN_DIR}/logs/repair_robot_body_static_tf_v7.log" 2>&1 || true
    BODY_STATIC_TF_REPAIR="$(repairv static_body_tf_repair NO)"
    run_tf_discovery "after_body_tf_repair"
  fi
}

write_final_summary() {
  local reason="${1:-UNKNOWN}"
  local rviz manual explore current recommended pose frame tf_ready
  rviz="${RUN_DIR}/rviz_only_v4_summary.md"
  manual="${RUN_DIR}/manual_goal_v4_summary.md"
  explore="${RUN_DIR}/explore_lite_v4_summary.md"
  pose="$(pose_stability_value)"
  frame="$(selected_frame_value)"
  tf_ready="$(tf_chain_ready_value)"

  current="No blocker: ready for longer validation."
  recommended=RUN_LONG_VALIDATION
  if [ "${ABORT_REQUESTED}" = "1" ]; then
    current="Run was interrupted; emergency stop was requested."
    recommended=EMERGENCY_STOP
  elif [ "$(spawn_evidence_value)" != "PASS" ]; then
    current="TurtleBot3 runtime spawn evidence is not confirmed."
    recommended=FIX_SAFE_POSE
  elif [ "${pose}" = "FAIL" ]; then
    current="$(posev root_cause "TurtleBot3 pose is physically unstable.")"
    recommended=FIX_ROBOT_PHYSICS
  elif [ "${frame}" = "NONE" ] && [ "$(tfv tf_root_cause UNKNOWN)" = "ODOM_BASE_TF_MISSING" ]; then
    current="Odom to robot base TF is missing."
    recommended=FIX_ODOM_TF
  elif [ "$(tfv tf_root_cause UNKNOWN)" = "BASE_STATIC_TF_MISSING" ]; then
    current="Robot body static TF is missing."
    recommended=FIX_BODY_STATIC_TF
  elif [ "$(tfv tf_root_cause UNKNOWN)" = "MAP_ODOM_TF_MISSING" ]; then
    current="map to odom TF is missing."
    recommended=FIX_MAP_ODOM_TF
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
# Official Safe Pose TF Visual Explore V7 Final Summary

Generated: $(date -Is)
run_dir=${RUN_DIR}
finalizer_reason=${reason}
interrupted=$([ "${INTERRUPTED}" = "1" ] && echo YES || echo NO)
robot_spawn_x=${ROBOT_X:-2.5}
robot_spawn_y=${ROBOT_Y:-2.5}
robot_spawn_z=${ROBOT_Z:-0.01}
launch_started=$(if [ -s "${RUN_DIR}/official_safe_pose_core_v7.pid" ]; then echo PASS; else echo FAIL; fi)
spawn_evidence=$(spawn_evidence_value)
log_spawn_success=$(analysisv log_spawn_success NO)
robot_description_topic=$(snapv robot_description_topic FAIL)
joint_states_topic=$(snapv joint_states_topic FAIL)
scan_topic=$(snapv scan_topic FAIL)
odom_topic=$(snapv odom_topic FAIL)
map_topic=$(snapv map_topic FAIL)
map_metadata_topic=$(snapv map_metadata_topic FAIL)
nav2_lifecycle_active=$(snapv nav2_lifecycle_active FAIL)
navigate_to_pose_action=$(snapv navigate_to_pose_action FAIL)
costmap_out_of_bounds=$(analysisv costmap_out_of_bounds NO)
pose_stability=${pose}
selected_robot_base_frame=${frame}
tf_chain_ready=${tf_ready}
tf_root_cause=$(tfv tf_root_cause UNKNOWN)
body_static_tf_repair=$(repairv static_body_tf_repair NO)
core_ready_for_manual_goal=$(manual_gate_ready && echo PASS || echo FAIL)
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
  GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/export_official_safe_pose_tf_visual_explore_v7_package.sh" "${RUN_DIR}" >"${RUN_DIR}/logs/export_official_safe_pose_tf_visual_explore_v7_package.log" 2>&1 || true
}

trap 'ABORT_REQUESTED=1; INTERRUPTED=1; cleanup_children; finalize INTERRUPTED; exit 130' INT
trap 'ABORT_REQUESTED=1; cleanup_children; finalize TERMINATED; exit 143' TERM
trap 'finalize EXIT' EXIT

write_stage pipeline STARTED "run_dir=${RUN_DIR}"
GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/emergency_stop_ground_explore_v4.sh" >"${RUN_DIR}/logs/preflight_emergency_stop.log" 2>&1 || true

# shellcheck disable=SC1091
source "${ROOT}/scripts/env_ground_explore_host_final.sh" >"${RUN_DIR}/logs/official_safe_pose_v7_env.log" 2>&1 || true
export HOME="/home/nuaa"
export ROS_LOG_DIR="${RUN_DIR}/ros-log"

ROBOT_X="${GROUND_EXPLORE_ROBOT_X:-2.5}"
ROBOT_Y="${GROUND_EXPLORE_ROBOT_Y:-2.5}"
ROBOT_Z="${GROUND_EXPLORE_ROBOT_Z:-0.01}"
ROBOT_YAW="${GROUND_EXPLORE_ROBOT_YAW:-0.0}"

write_stage core_launch STARTED "x=${ROBOT_X},y=${ROBOT_Y},z=${ROBOT_Z},yaw=${ROBOT_YAW}"
ros2 launch "${LAUNCH}" \
  slam:=True headless:=False use_rviz:=False \
  robot_x:="${ROBOT_X}" robot_y:="${ROBOT_Y}" robot_z:="${ROBOT_Z}" robot_yaw:="${ROBOT_YAW}" \
  >"${RUN_DIR}/logs/official_safe_pose_core_v7.log" 2>&1 &
CORE_PID="$!"
record_child "${CORE_PID}"
echo "${CORE_PID}" >"${RUN_DIR}/official_safe_pose_core_v7.pid"
write_stage core_launch RUNNING "pid=${CORE_PID}"

for i in $(seq 1 24); do
  [ "${ABORT_REQUESTED}" = "1" ] && break
  sleep 10
  collect_snapshot "${i}"
  if [ "${i}" -eq 6 ] || [ "${i}" -eq 12 ] || [ "${i}" -eq 18 ] || [ "${i}" -eq 24 ]; then
    run_tf_discovery "${i}"
    maybe_repair_body_tf
  fi
  if [ "${RVIZ_ATTEMPTED}" = "NO" ] && rviz_gate_ready; then
    RVIZ_ATTEMPTED=YES
    run_stage rviz_only_v7 75 "${RUN_DIR}/logs/rviz_only_v7_stdout.log" env GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/host_run_rviz_only_v4.sh" || true
  fi
  if manual_gate_ready; then
    write_stage core_wait PASS "manual_gate_ready_at_${i}0s"
    break
  fi
done

if [ "${RVIZ_ATTEMPTED}" = "NO" ] && rviz_gate_ready; then
  RVIZ_ATTEMPTED=YES
  run_stage rviz_only_v7 75 "${RUN_DIR}/logs/rviz_only_v7_stdout.log" env GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/host_run_rviz_only_v4.sh" || true
fi

if manual_gate_ready; then
  run_stage manual_goal_v7 150 "${RUN_DIR}/logs/manual_goal_v7_stdout.log" env GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/host_run_manual_goal_v4.sh" || true
  if manual_success_enough_for_explore; then
    run_stage explore_lite_v7 260 "${RUN_DIR}/logs/explore_lite_v7_stdout.log" env GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/host_run_explore_lite_v4.sh" || true
  else
    cat >"${RUN_DIR}/explore_lite_v4_summary.md" <<EOF
explore_lite_v4=NOT_RUN
frontier_generated=NOT_RUN
explore_goal_sent=NOT_RUN
explore_goal_accepted=NOT_RUN
odom_moved_distance_m=NOT_RUN
root_cause=Manual goal gate did not produce enough motion evidence.
EOF
  fi
else
  write_stage manual_goal_v7 SKIPPED "manual_gate_not_ready"
  cat >"${RUN_DIR}/manual_goal_v4_summary.md" <<EOF
manual_goal_v4=NOT_RUN
manual_goal_accepted=NOT_RUN
nav2_plan_seen=NOT_RUN
cmd_vel_nonzero_seen=NOT_RUN
odom_moved_distance_m=NOT_RUN
root_cause=TF/Nav2/manual gate was not ready.
EOF
  cat >"${RUN_DIR}/explore_lite_v4_summary.md" <<EOF
explore_lite_v4=NOT_RUN
frontier_generated=NOT_RUN
explore_goal_sent=NOT_RUN
explore_goal_accepted=NOT_RUN
odom_moved_distance_m=NOT_RUN
root_cause=Manual goal did not run.
EOF
fi

write_stage pipeline PASS "normal_tail_reached"
finalize NORMAL
cat "${FINAL_SUMMARY}" 2>/dev/null || true
