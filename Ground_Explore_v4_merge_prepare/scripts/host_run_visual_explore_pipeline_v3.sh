#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
RUN_DIR="${ROOT}/test-log/$(date +%Y%m%d_%H%M%S)_visual_explore_pipeline_v3"
LATEST="${ROOT}/test-log/latest"
FINAL_SUMMARY="${RUN_DIR}/VISUAL_EXPLORE_PIPELINE_V3_FINAL_SUMMARY.md"
STAGE_STATUS="${RUN_DIR}/summaries/visual_explore_pipeline_v3_stage_status.md"
PKG="${ROOT}/latest_visual_explore_pipeline_v3_package.tar.gz"
FINALIZED=0
INTERRUPTED=0

mkdir -p "${RUN_DIR}/logs" "${RUN_DIR}/summaries" "${RUN_DIR}/reports" "${RUN_DIR}/ros-log"
rm -f "${LATEST}"
ln -s "${RUN_DIR}" "${LATEST}"
echo "cd ${ROOT} && bash scripts/host_run_visual_explore_pipeline_v3.sh" >"${RUN_DIR}/one_command.txt"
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
  local file="$1" key="$2" default="${3:-FAIL}"
  local got
  got="$(grep -h "^${key}=" "${file}" 2>/dev/null | tail -1 | cut -d= -f2-)"
  [ -n "${got}" ] && echo "${got}" || echo "${default}"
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
  if wait "${pid}" >/dev/null 2>&1; then
    write_stage "${stage}" PASS "completed"
    return 0
  fi
  write_stage "${stage}" FAIL "nonzero_exit"
  return 1
}
write_final_summary() {
  local reason="${1:-UNKNOWN}"
  local core="${RUN_DIR}/center_spawn_core_v3_summary.md"
  local rviz="${RUN_DIR}/rviz_only_v3_summary.md"
  local manual="${RUN_DIR}/manual_goal_v3_summary.md"
  local explore="${RUN_DIR}/explore_lite_v3_summary.md"

  local robot_spawn_x robot_spawn_y center_spawn_core_v3 map_topic scan_topic odom_topic tf_odom_base_footprint tf_base_footprint_base_link tf_map_base costmap_out_of_bounds nav2_lifecycle_active navigate_to_pose_action
  local rviz_only_v3 manual_goal_v3 manual_goal_accepted nav2_plan_seen cmd_vel_nonzero_seen odom_moved_distance_m explore_lite_v3 frontier_generated explore_goal_sent explore_goal_accepted explore_odom_moved_distance_m
  robot_spawn_x="$(value "${core}" robot_spawn_x "${GROUND_EXPLORE_ROBOT_X:-1.0}")"
  robot_spawn_y="$(value "${core}" robot_spawn_y "${GROUND_EXPLORE_ROBOT_Y:-1.0}")"
  center_spawn_core_v3="$(value "${core}" center_spawn_core_v3 FAIL)"
  map_topic="$(value "${core}" map_topic FAIL)"
  scan_topic="$(value "${core}" scan_topic FAIL)"
  odom_topic="$(value "${core}" odom_topic FAIL)"
  tf_odom_base_footprint="$(value "${core}" tf_odom_base_footprint FAIL)"
  tf_base_footprint_base_link="$(value "${core}" tf_base_footprint_base_link FAIL)"
  tf_map_base="$(value "${core}" tf_map_base FAIL)"
  costmap_out_of_bounds="$(value "${core}" costmap_out_of_bounds NO)"
  nav2_lifecycle_active="$(value "${core}" nav2_lifecycle_active FAIL)"
  navigate_to_pose_action="$(value "${core}" navigate_to_pose_action FAIL)"
  rviz_only_v3="$(value "${rviz}" rviz_only_v3 NOT_RUN)"
  manual_goal_v3="$(value "${manual}" manual_goal_v3 NOT_RUN)"
  manual_goal_accepted="$(value "${manual}" manual_goal_accepted NOT_RUN)"
  nav2_plan_seen="$(value "${manual}" nav2_plan_seen NOT_RUN)"
  cmd_vel_nonzero_seen="$(value "${manual}" cmd_vel_nonzero_seen NOT_RUN)"
  odom_moved_distance_m="$(value "${manual}" odom_moved_distance_m NOT_RUN)"
  explore_lite_v3="$(value "${explore}" explore_lite_v3 NOT_RUN)"
  frontier_generated="$(value "${explore}" frontier_generated NOT_RUN)"
  explore_goal_sent="$(value "${explore}" explore_goal_sent NOT_RUN)"
  explore_goal_accepted="$(value "${explore}" explore_goal_accepted NOT_RUN)"
  explore_odom_moved_distance_m="$(value "${explore}" odom_moved_distance_m NOT_RUN)"

  local current_smallest_blocker recommended_next_fix
  current_smallest_blocker="No blocker: ready for longer validation."
  recommended_next_fix=RUN_LONG_VALIDATION
  if [ "${center_spawn_core_v3}" = "FAIL" ]; then
    current_smallest_blocker="$(value "${core}" root_cause "Center-spawn core did not become ready.")"
    recommended_next_fix=FIX_CENTER_SPAWN
  elif [ "${tf_odom_base_footprint}" != "PASS" ] || [ "${tf_base_footprint_base_link}" != "PASS" ] || [ "${tf_map_base}" != "PASS" ]; then
    current_smallest_blocker="TF chain odom/base/map is incomplete."
    recommended_next_fix=FIX_TF
  elif [ "${map_topic}" != "PASS" ]; then
    current_smallest_blocker="SLAM map is not available."
    recommended_next_fix=FIX_SLAM
  elif [ "${costmap_out_of_bounds}" = "YES" ] || [ "${nav2_lifecycle_active}" != "PASS" ] || [ "${navigate_to_pose_action}" != "PASS" ]; then
    current_smallest_blocker="Nav2 is not ready or costmap still reports robot out of bounds."
    recommended_next_fix=FIX_NAV2
  elif [ "${manual_goal_v3}" != "PASS" ]; then
    current_smallest_blocker="$(value "${manual}" root_cause "Manual goal did not pass.")"
    recommended_next_fix=FIX_MANUAL_GOAL
  elif [ "${explore_lite_v3}" != "PASS" ]; then
    current_smallest_blocker="$(value "${explore}" root_cause "explore_lite did not pass.")"
    recommended_next_fix=FIX_EXPLORE
  fi

  cat >"${FINAL_SUMMARY}" <<EOF
# Visual Explore Pipeline V3 Final Summary

Generated: $(date -Is)
run_dir=${RUN_DIR}
finalizer_reason=${reason}
interrupted=$([ "${INTERRUPTED}" = "1" ] && echo YES || echo NO)
robot_spawn_x=${robot_spawn_x}
robot_spawn_y=${robot_spawn_y}
center_spawn_core_v3=${center_spawn_core_v3}
map_topic=${map_topic}
scan_topic=${scan_topic}
odom_topic=${odom_topic}
tf_odom_base_footprint=${tf_odom_base_footprint}
tf_base_footprint_base_link=${tf_base_footprint_base_link}
tf_map_base=${tf_map_base}
costmap_out_of_bounds=${costmap_out_of_bounds}
nav2_lifecycle_active=${nav2_lifecycle_active}
navigate_to_pose_action=${navigate_to_pose_action}
rviz_only_v3=${rviz_only_v3}
manual_goal_v3=${manual_goal_v3}
manual_goal_accepted=${manual_goal_accepted}
nav2_plan_seen=${nav2_plan_seen}
cmd_vel_nonzero_seen=${cmd_vel_nonzero_seen}
odom_moved_distance_m=${odom_moved_distance_m}
explore_lite_v3=${explore_lite_v3}
frontier_generated=${frontier_generated}
explore_goal_sent=${explore_goal_sent}
explore_goal_accepted=${explore_goal_accepted}
explore_odom_moved_distance_m=${explore_odom_moved_distance_m}
current_smallest_blocker=${current_smallest_blocker}
recommended_next_fix=${recommended_next_fix}
package_path=${PKG}
EOF
}
finalize() {
  local reason="${1:-UNKNOWN}"
  if [ "${FINALIZED}" = "1" ]; then return 0; fi
  FINALIZED=1
  write_stage finalize STARTED "${reason}"
  write_final_summary "${reason}"
  GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/export_visual_explore_pipeline_v3_package.sh" "${RUN_DIR}" >"${RUN_DIR}/logs/export_visual_explore_pipeline_v3_package.log" 2>&1 || true
  write_stage finalize PASS "${reason}"
}

trap 'INTERRUPTED=1; finalize INTERRUPTED; exit 130' INT
trap 'finalize TERMINATED; exit 143' TERM
trap 'finalize EXIT' EXIT

write_stage pipeline STARTED "run_dir=${RUN_DIR}"
run_stage stop_ground_explore_host_processes 45 "${RUN_DIR}/logs/stop_v3.log" bash "${ROOT}/scripts/stop_ground_explore_host_processes.sh" || true

run_stage center_spawn_core_v3 620 "${RUN_DIR}/logs/center_spawn_core_v3_stdout.log" env GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/host_run_center_spawn_core_v3.sh" || true
core_result="$(value "${RUN_DIR}/center_spawn_core_v3_summary.md" center_spawn_core_v3 FAIL)"

if [ "${core_result}" = "PASS" ] || [ "${core_result}" = "PARTIAL" ]; then
  run_stage rviz_only_v3 70 "${RUN_DIR}/logs/rviz_only_v3_stdout.log" env GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/host_run_rviz_only_v3.sh" || true
else
  cat >"${RUN_DIR}/rviz_only_v3_summary.md" <<EOF
rviz_only_v3=NOT_RUN
root_cause=Center-spawn core failed.
EOF
  write_stage rviz_only_v3 SKIPPED "core_failed"
fi

if [ "${core_result}" = "PASS" ] || [ "${core_result}" = "PARTIAL" ]; then
  run_stage manual_goal_v3 140 "${RUN_DIR}/logs/manual_goal_v3_stdout.log" env GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/host_run_manual_goal_v3.sh" || true
else
  cat >"${RUN_DIR}/manual_goal_v3_summary.md" <<EOF
manual_goal_v3=NOT_RUN
manual_goal_accepted=NOT_RUN
nav2_plan_seen=NOT_RUN
cmd_vel_nonzero_seen=NOT_RUN
odom_moved_distance_m=NOT_RUN
root_cause=Center-spawn core failed.
EOF
  write_stage manual_goal_v3 SKIPPED "core_failed"
fi

manual_result="$(value "${RUN_DIR}/manual_goal_v3_summary.md" manual_goal_v3 NOT_RUN)"
if [ "${manual_result}" = "PASS" ]; then
  run_stage explore_lite_v3 250 "${RUN_DIR}/logs/explore_lite_v3_stdout.log" env GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" GROUND_EXPLORE_EXPLORE_SAMPLE_SECONDS=180 bash "${ROOT}/scripts/host_run_explore_lite_v3.sh" || true
else
  cat >"${RUN_DIR}/explore_lite_v3_summary.md" <<EOF
explore_lite_v3=NOT_RUN
frontier_generated=NOT_RUN
explore_goal_sent=NOT_RUN
explore_goal_accepted=NOT_RUN
odom_moved_distance_m=NOT_RUN
root_cause=Manual goal did not pass.
EOF
  write_stage explore_lite_v3 SKIPPED "manual_goal_not_pass"
fi

write_stage pipeline PASS "normal_tail_reached"
finalize NORMAL
cat "${FINAL_SUMMARY}" 2>/dev/null || true
