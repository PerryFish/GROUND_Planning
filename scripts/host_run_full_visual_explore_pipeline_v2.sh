#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
RUN_ID="$(date +%Y%m%d_%H%M%S)_host_full_visual_explore_v2"
RUN_DIR="${ROOT}/test-log/${RUN_ID}"
LATEST="${ROOT}/test-log/latest"
RVIZ_CFG="${ROOT}/rviz/ground_explore_v4_visual.rviz"
FINAL_SUMMARY="${RUN_DIR}/HOST_FULL_PIPELINE_V2_FINAL_SUMMARY.md"
PARTIAL_SUMMARY="${RUN_DIR}/HOST_FULL_PIPELINE_V2_PARTIAL_SUMMARY.md"
STAGE_STATUS="${RUN_DIR}/summaries/stage_status.md"

FINALIZED=0
INTERRUPTED=0
FINALIZER_REASON=UNKNOWN
OFFICIAL_PID=""

mkdir -p "${RUN_DIR}/logs" "${RUN_DIR}/summaries" "${RUN_DIR}/snapshots" "${RUN_DIR}/commands" "${RUN_DIR}/reports" "${RUN_DIR}/ros-log" "${ROOT}/reports"
rm -f "${LATEST}"
ln -s "${RUN_DIR}" "${LATEST}"
echo "${RUN_DIR}" >"${ROOT}/test-log/latest_host_full_visual_explore_v2_run_dir.txt"
echo "cd ${ROOT} && bash scripts/host_run_full_visual_explore_pipeline_v2.sh" >"${RUN_DIR}/commands/one_command.txt"
: >"${STAGE_STATUS}"

write_stage_status() {
  local stage="$1"
  local status="$2"
  local reason="${3:-}"
  {
    echo "stage=${stage}"
    echo "status=${status}"
    echo "timestamp=$(date -Is)"
    echo "reason=${reason}"
    echo
  } >>"${STAGE_STATUS}"
}

finalize() {
  local reason="${1:-UNKNOWN}"
  if [ "${FINALIZED:-0}" = "1" ]; then
    return 0
  fi
  FINALIZED=1
  FINALIZER_REASON="${reason}"
  export GROUND_EXPLORE_RUN_DIR="${RUN_DIR}"
  export GROUND_EXPLORE_FINALIZER_REASON="${reason}"
  write_stage_status "finalize" "STARTED" "${reason}"
  bash "${ROOT}/scripts/finalize_host_full_pipeline_v2.sh" >"${RUN_DIR}/logs/finalize_host_full_pipeline_v2_${reason}.log" 2>&1 || true
  write_stage_status "finalize" "PASS" "${reason}"
}

trap 'INTERRUPTED=1; finalize INTERRUPTED; exit 130' INT
trap 'finalize TERMINATED; exit 143' TERM
trap 'finalize EXIT' EXIT

value_from_file() {
  local file="$1"
  local key="$2"
  grep -h "^${key}=" "${file}" 2>/dev/null | tail -1 | cut -d= -f2-
}
snap_value() {
  local stage="$1"
  local key="$2"
  value_from_file "${RUN_DIR}/snapshots/snapshot_${stage}.md" "${key}"
}
summary_value() {
  local file="$1"
  local key="$2"
  value_from_file "${file}" "${key}"
}
wait_pid_bounded() {
  local pid="$1"
  local max_seconds="$2"
  local label="$3"
  local waited=0
  while kill -0 "${pid}" >/dev/null 2>&1; do
    if [ "${waited}" -ge "${max_seconds}" ]; then
      echo "${label} timeout after ${max_seconds}s, pid=${pid}" >>"${RUN_DIR}/logs/pipeline_timeouts.log"
      kill -TERM "${pid}" >/dev/null 2>&1 || true
      sleep 2
      kill -KILL "${pid}" >/dev/null 2>&1 || true
      return 124
    fi
    sleep 2
    waited=$((waited + 2))
  done
  wait "${pid}" >/dev/null 2>&1 || return $?
}
run_background_stage() {
  local stage="$1"
  local max_seconds="$2"
  local logfile="$3"
  shift 3
  write_stage_status "${stage}" "STARTED" "timeout=${max_seconds}s"
  "$@" >"${logfile}" 2>&1 &
  local pid="$!"
  echo "${pid}" >"${RUN_DIR}/${stage}.pid"
  write_stage_status "${stage}" "RUNNING" "pid=${pid}"
  if wait_pid_bounded "${pid}" "${max_seconds}" "${stage}"; then
    write_stage_status "${stage}" "PASS" "completed"
    return 0
  fi
  write_stage_status "${stage}" "FAIL" "failed_or_timed_out"
  return 1
}
snapshot() {
  local stage="$1"
  write_stage_status "snapshot_${stage}" "STARTED" ""
  GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" timeout 40 bash "${ROOT}/scripts/snapshot_host_ros_graph_final.sh" >"${RUN_DIR}/logs/snapshot_${stage}.stdout.log" 2>&1 || true
  cp "${LATEST}/host_ros_graph_snapshot_final.md" "${RUN_DIR}/snapshots/snapshot_${stage}.md" 2>/dev/null || true
  write_stage_status "snapshot_${stage}" "PASS" "snapshot_attempted"
}
core_ready_from_stage() {
  local stage="$1"
  [ "$(snap_value "${stage}" robot_description_topic)" = "PASS" ] &&
  [ "$(snap_value "${stage}" joint_states_topic)" = "PASS" ] &&
  [ "$(snap_value "${stage}" scan_topic)" = "PASS" ] &&
  [ "$(snap_value "${stage}" odom_topic)" = "PASS" ] &&
  [ "$(snap_value "${stage}" tf_odom_base_footprint)" = "PASS" ] &&
  [ "$(snap_value "${stage}" tf_base_footprint_base_link)" = "PASS" ] &&
  [ "$(snap_value "${stage}" map_topic)" = "PASS" ] &&
  [ "$(snap_value "${stage}" tf_map_base)" = "PASS" ] &&
  [ "$(snap_value "${stage}" nav2_lifecycle_active)" = "PASS" ] &&
  [ "$(snap_value "${stage}" navigate_to_pose_action)" = "PASS" ]
}
body_tf_missing_with_map() {
  local stage="$1"
  [ "$(snap_value "${stage}" map_topic)" = "PASS" ] &&
  { [ "$(snap_value "${stage}" tf_map_odom)" = "PASS" ] || [ "$(snap_value "${stage}" tf_map_base)" = "PASS" ]; } &&
  { [ "$(snap_value "${stage}" tf_odom_base_footprint)" = "FAIL" ] || [ "$(snap_value "${stage}" tf_base_footprint_base_link)" = "FAIL" ]; }
}
detect_tf_root_from_stage() {
  local stage="$1"
  if [ "$(snap_value "${stage}" map_topic)" = "PASS" ] && [ "$(snap_value "${stage}" scan_topic)" = "FAIL" ] && [ "$(snap_value "${stage}" odom_topic)" = "FAIL" ]; then
    echo "TB3_NOT_SPAWNED"
  elif [ "$(snap_value "${stage}" robot_description_topic)" = "FAIL" ] || [ "$(snap_value "${stage}" tf_static_topic)" = "FAIL" ]; then
    echo "ROBOT_STATE_PUBLISHER_MISSING"
  elif [ "$(snap_value "${stage}" scan_topic)" = "PASS" ] && [ "$(snap_value "${stage}" odom_topic)" = "FAIL" ]; then
    echo "DIFF_DRIVE_ODOM_PLUGIN_MISSING"
  elif [ "$(snap_value "${stage}" odom_topic)" = "PASS" ] && [ "$(snap_value "${stage}" tf_odom_base_footprint)" = "FAIL" ]; then
    echo "ODOM_TF_NOT_PUBLISHED"
  elif [ "$(snap_value "${stage}" tf_odom_base_footprint)" = "PASS" ] && [ "$(snap_value "${stage}" tf_base_footprint_base_link)" = "FAIL" ]; then
    echo "BASE_STATIC_TF_MISSING"
  elif [ "$(snap_value "${stage}" tf_map_odom)" = "PASS" ] && [ "$(snap_value "${stage}" tf_map_base)" = "FAIL" ]; then
    echo "BASE_TF_CHAIN_BROKEN"
  else
    echo "UNKNOWN"
  fi
}

write_stage_status "pipeline" "STARTED" "run_dir=${RUN_DIR}"

run_background_stage "stop_ground_explore_host_processes" 45 "${RUN_DIR}/logs/stop_ground_explore_host_processes.log" \
  bash "${ROOT}/scripts/stop_ground_explore_host_processes.sh" || true

# shellcheck disable=SC1091
source "${ROOT}/scripts/env_ground_explore_host_final.sh" >"${RUN_DIR}/logs/env_ground_explore_host_final.log" 2>&1 || true
export ROS_LOG_DIR="${RUN_DIR}/ros-log"
write_stage_status "env" "$([ "${HOME:-}" = "/home/nuaa" ] && echo PASS || echo FAIL)" "HOME=${HOME:-UNKNOWN}"

env_real_home=FAIL
[ "${HOME:-}" = "/home/nuaa" ] && env_real_home=PASS
port_11345_free_before_launch="$(summary_value "${RUN_DIR}/stop_ground_explore_host_processes_summary.md" port_11345_free)"
[ -n "${port_11345_free_before_launch}" ] || port_11345_free_before_launch=UNKNOWN
if ss -ltnp 2>/dev/null | grep -q ':11345'; then
  port_11345_free_before_launch=FAIL
else
  port_11345_free_before_launch=PASS
fi

official_launch_started=FAIL
official_candidate_core_ready=FAIL
repair_result=NOT_RUN
detected_tf_root=UNKNOWN
fallback_split_used=NO
manual_goal_result=NOT_RUN
explore_result=NOT_RUN
last_stage="official_00"

if [ "${env_real_home}" = "PASS" ] && [ "${port_11345_free_before_launch}" = "PASS" ]; then
  write_stage_status "official_launch" "STARTED" "tb3_simulation_launch"
  ros2 launch nav2_bringup tb3_simulation_launch.py slam:=True headless:=False use_rviz:=True \
    >"${RUN_DIR}/logs/official_candidate_launch.log" 2>&1 &
  OFFICIAL_PID="$!"
  echo "${OFFICIAL_PID}" >"${RUN_DIR}/official_candidate_launch.pid"
  official_launch_started=PASS
  write_stage_status "official_launch" "RUNNING" "pid=${OFFICIAL_PID}"
else
  echo "official launch skipped: env_real_home=${env_real_home} port_11345_free_before_launch=${port_11345_free_before_launch}" >"${RUN_DIR}/logs/official_candidate_launch.log"
  write_stage_status "official_launch" "SKIPPED" "env_or_port_not_ready"
fi

if [ "${official_launch_started}" = "PASS" ]; then
  for i in $(seq 1 18); do
    sleep 10
    stage="$(printf 'official_%02d' "${i}")"
    snapshot "${stage}"
    last_stage="${stage}"
    if core_ready_from_stage "${stage}"; then
      official_candidate_core_ready=PASS
      write_stage_status "official_wait" "PASS" "core_ready_at=${stage}"
      break
    fi
    write_stage_status "official_wait" "RUNNING" "last_snapshot=${stage}"
  done
  [ "${official_candidate_core_ready}" = "PASS" ] || write_stage_status "official_wait" "FAIL" "core_not_ready_after_180s"
  detected_tf_root="$(detect_tf_root_from_stage "${last_stage}")"
fi

cat >"${RUN_DIR}/summaries/official_candidate_summary.md" <<EOF
# Official Candidate Summary V2

Generated: $(date -Is)

official_launch_started=${official_launch_started}
official_candidate_core_ready=${official_candidate_core_ready}
fallback_split_used=NO
detected_root=${detected_tf_root}
last_snapshot=${RUN_DIR}/snapshots/snapshot_${last_stage}.md
gzserver_alive=$(snap_value "${last_stage}" gzserver_alive)
gzclient_alive=$(snap_value "${last_stage}" gzclient_alive)
rviz_alive=$(snap_value "${last_stage}" rviz_alive)
robot_description_topic=$(snap_value "${last_stage}" robot_description_topic)
joint_states_topic=$(snap_value "${last_stage}" joint_states_topic)
scan_topic=$(snap_value "${last_stage}" scan_topic)
odom_topic=$(snap_value "${last_stage}" odom_topic)
tf_odom_base_footprint=$(snap_value "${last_stage}" tf_odom_base_footprint)
tf_base_footprint_base_link=$(snap_value "${last_stage}" tf_base_footprint_base_link)
map_topic=$(snap_value "${last_stage}" map_topic)
tf_map_odom=$(snap_value "${last_stage}" tf_map_odom)
tf_map_base=$(snap_value "${last_stage}" tf_map_base)
nav2_lifecycle_active=$(snap_value "${last_stage}" nav2_lifecycle_active)
navigate_to_pose_action=$(snap_value "${last_stage}" navigate_to_pose_action)
EOF

if [ "${official_candidate_core_ready}" = "FAIL" ] && body_tf_missing_with_map "${last_stage}"; then
  run_background_stage "repair_tb3_body_tf_and_spawn" 110 "${RUN_DIR}/logs/repair_tb3_body_tf_and_spawn.log" \
    env GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/repair_tb3_body_tf_and_spawn.sh" || true
  repair_result="$(summary_value "${RUN_DIR}/repair_tb3_body_tf_and_spawn_summary.md" repair_tb3_body_tf_and_spawn)"
  [ -n "${repair_result}" ] || repair_result=FAIL
  detected_tf_root="$(summary_value "${RUN_DIR}/repair_tb3_body_tf_and_spawn_summary.md" detected_root)"
  [ -n "${detected_tf_root}" ] || detected_tf_root="$(detect_tf_root_from_stage "${last_stage}")"
  snapshot "after_repair"
  last_stage="after_repair"
  if core_ready_from_stage "${last_stage}"; then
    official_candidate_core_ready=PASS
  fi
else
  cat >"${RUN_DIR}/repair_tb3_body_tf_and_spawn_summary.md" <<EOF
# Repair TB3 Body TF And Spawn Summary

repair_tb3_body_tf_and_spawn=NOT_RUN
detected_root=${detected_tf_root}
root_cause=Repair gate did not match map-present/body-TF-missing state.
EOF
  write_stage_status "repair_tb3_body_tf_and_spawn" "SKIPPED" "repair_gate_not_matched"
fi

if [ "${official_candidate_core_ready}" = "FAIL" ]; then
  fallback_split_used=YES
  run_background_stage "split_fallback" 460 "${RUN_DIR}/logs/split_fallback_stdout.log" \
    env GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/host_run_split_fallback_final.sh" || true
  cp "${RUN_DIR}/host_split_fallback_final_summary.md" "${RUN_DIR}/summaries/split_fallback_summary.md" 2>/dev/null || true
  snapshot "after_split"
  last_stage="after_split"
else
  cat >"${RUN_DIR}/summaries/split_fallback_summary.md" <<EOF
# Split Fallback Summary

split_core_ready=NOT_RUN
root_cause=Official launch reached core readiness.
EOF
  write_stage_status "split_fallback" "SKIPPED" "official_core_ready"
fi

core_ready=FAIL
if core_ready_from_stage "${last_stage}"; then
  core_ready=PASS
fi
write_stage_status "core_ready_gate" "${core_ready}" "last_stage=${last_stage}"

if [ "${core_ready}" = "PASS" ]; then
  if ! pgrep -x rviz2 >/dev/null 2>&1 && [ -r "${RVIZ_CFG}" ]; then
    rviz2 -d "${RVIZ_CFG}" >"${RUN_DIR}/logs/rviz_after_core_ready.log" 2>&1 &
    echo "$!" >"${RUN_DIR}/rviz_after_core_ready.pid"
  fi
  run_background_stage "manual_goal" 190 "${RUN_DIR}/logs/manual_goal_stdout.log" \
    env GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/host_run_manual_goal_final.sh" || true
  cp "${RUN_DIR}/host_manual_goal_final_summary.md" "${RUN_DIR}/summaries/manual_goal_summary.md" 2>/dev/null || true
  snapshot "after_manual_goal"
else
  cat >"${RUN_DIR}/summaries/manual_goal_summary.md" <<EOF
# Manual Goal Summary

manual_goal_result=NOT_RUN
manual_goal_accepted=NOT_RUN
nav2_plan_seen=NOT_RUN
cmd_vel_nonzero_seen=NOT_RUN
odom_moved_distance_m=NOT_RUN
root_cause=Core readiness gate failed; manual goal was not run.
EOF
  write_stage_status "manual_goal" "SKIPPED" "core_not_ready"
fi

manual_goal_result="$(summary_value "${RUN_DIR}/summaries/manual_goal_summary.md" host_manual_goal_final)"
[ -n "${manual_goal_result}" ] || manual_goal_result="$(summary_value "${RUN_DIR}/summaries/manual_goal_summary.md" manual_goal_result)"
[ -n "${manual_goal_result}" ] || manual_goal_result=NOT_RUN

if [ "${manual_goal_result}" = "PASS" ]; then
  run_background_stage "explore_lite" 250 "${RUN_DIR}/logs/explore_lite_stdout.log" \
    env GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" GROUND_EXPLORE_EXPLORE_SAMPLE_SECONDS=180 bash "${ROOT}/scripts/host_run_explore_lite_final.sh" || true
  cp "${RUN_DIR}/host_explore_lite_final_summary.md" "${RUN_DIR}/summaries/explore_lite_summary.md" 2>/dev/null || true
  snapshot "after_explore_lite"
else
  cat >"${RUN_DIR}/summaries/explore_lite_summary.md" <<EOF
# Explore Lite Summary

explore_result=NOT_RUN
frontier_generated=NOT_RUN
explore_goal_sent=NOT_RUN
explore_goal_accepted=NOT_RUN
odom_moved_distance_m=NOT_RUN
root_cause=Manual goal gate failed; explore_lite was not run.
EOF
  write_stage_status "explore_lite" "SKIPPED" "manual_goal_not_pass"
fi

explore_result="$(summary_value "${RUN_DIR}/summaries/explore_lite_summary.md" host_explore_lite_final)"
[ -n "${explore_result}" ] || explore_result="$(summary_value "${RUN_DIR}/summaries/explore_lite_summary.md" explore_result)"
[ -n "${explore_result}" ] || explore_result=NOT_RUN

echo "fallback_split_used=${fallback_split_used}" >>"${RUN_DIR}/summaries/official_candidate_summary.md"
echo "detected_root=${detected_tf_root}" >>"${RUN_DIR}/summaries/official_candidate_summary.md"
echo "repair_tb3_body_tf_and_spawn=${repair_result}" >>"${RUN_DIR}/summaries/official_candidate_summary.md"

cp "${ROOT}/reports/U0_host_env_real_home_fix.md" "${RUN_DIR}/reports/U0_host_env_real_home_fix.md" 2>/dev/null || true
write_stage_status "pipeline" "PASS" "normal_tail_reached"

finalize NORMAL

if [ -r "${FINAL_SUMMARY}" ]; then
  cat "${FINAL_SUMMARY}"
elif [ -r "${PARTIAL_SUMMARY}" ]; then
  cat "${PARTIAL_SUMMARY}"
else
  echo "ERROR: finalizer did not create summary under ${RUN_DIR}"
fi
