#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
RUN_DIR="${ROOT}/test-log/$(date +%Y%m%d_%H%M%S)_pose_search_visual_explore_v5"
LATEST="${ROOT}/test-log/latest"
FINAL_SUMMARY="${RUN_DIR}/POSE_SEARCH_VISUAL_EXPLORE_V5_FINAL_SUMMARY.md"
PKG="${ROOT}/latest_pose_search_visual_explore_v5_package.tar.gz"
STAGE_STATUS="${RUN_DIR}/summaries/pose_search_visual_explore_v5_stage_status.md"
FINALIZED=0
INTERRUPTED=0
ABORT_REQUESTED=0
declare -a CHILD_PIDS=()

mkdir -p "${RUN_DIR}/logs" "${RUN_DIR}/summaries" "${RUN_DIR}/snapshots" "${RUN_DIR}/reports" "${RUN_DIR}/ros-log"
rm -f "${LATEST}"
ln -s "${RUN_DIR}" "${LATEST}"
echo "cd ${ROOT} && bash scripts/host_run_pose_search_visual_explore_v5.sh" >"${RUN_DIR}/one_command.txt"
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
  GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/emergency_stop_ground_explore_v4.sh" >"${RUN_DIR}/logs/pose_search_v5_emergency_stop.log" 2>&1 || true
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
write_final_summary() {
  local reason="${1:-UNKNOWN}"
  local search="${RUN_DIR}/safe_spawn_pose_search_v5_summary.md"
  local dyn="${RUN_DIR}/dynamic_params_v5_summary.md"
  local tf="${RUN_DIR}/tf_frame_discovery_v5_summary.md"
  local rviz="${RUN_DIR}/rviz_only_v4_summary.md"
  local manual="${RUN_DIR}/manual_goal_v4_summary.md"
  local explore="${RUN_DIR}/explore_lite_v4_summary.md"

  local safe selected_x selected_y selected_z selected_yaw stable frame scan odom tf_ready map tf_map_base costmap dyn_result nav2 navigate manual_result explore_result current recommended
  safe="$(value "${search}" safe_spawn_pose_search_v5 FAIL)"
  selected_x="$(value "${search}" best_robot_x NONE)"
  selected_y="$(value "${search}" best_robot_y NONE)"
  selected_z="$(value "${search}" best_robot_z NONE)"
  selected_yaw="$(value "${search}" best_robot_yaw NONE)"
  stable="$(value "${search}" best_pose_stable UNKNOWN)"
  frame="$(value "${search}" best_selected_robot_base_frame NONE)"
  scan="$(value "${search}" best_scan_topic FAIL)"
  odom="$(value "${search}" best_odom_topic FAIL)"
  tf_ready="$(value "${search}" best_tf_chain_ready FAIL)"
  map="$(value "${search}" best_map_topic FAIL)"
  costmap="$(value "${search}" best_costmap_out_of_bounds NO)"
  dyn_result="$(value "${dyn}" dynamic_params_v5 FAIL)"
  tf_map_base="$(value "${tf}" map_${frame}_tf FAIL)"
  [ "${frame}" = "NONE" ] && tf_map_base=FAIL
  nav2="$(grep -h '^nav2_lifecycle_active=' "${RUN_DIR}/host_ros_graph_snapshot_final.md" 2>/dev/null | tail -1 | cut -d= -f2-)"; [ -n "${nav2}" ] || nav2=FAIL
  navigate="$(grep -h '^navigate_to_pose_action=' "${RUN_DIR}/host_ros_graph_snapshot_final.md" 2>/dev/null | tail -1 | cut -d= -f2-)"; [ -n "${navigate}" ] || navigate=FAIL
  manual_result="$(value "${manual}" manual_goal_v4 NOT_RUN)"
  explore_result="$(value "${explore}" explore_lite_v4 NOT_RUN)"

  current="No blocker: ready for longer validation."
  recommended=RUN_LONG_VALIDATION
  if [ "${safe}" = "FAIL" ]; then
    current="$(value "${search}" root_cause "No safe spawn pose was found.")"
    recommended=FIX_SAFE_SPAWN
  elif [ "${stable}" != "PASS" ]; then
    current="TurtleBot3 pose is unstable or flipping."
    recommended=FIX_ROBOT_PHYSICS
  elif [ "${frame}" = "NONE" ] || [ "${tf_ready}" != "PASS" ]; then
    current="Robot base frame could not be selected from TF."
    recommended=FIX_TF_FRAME
  elif [ "${map}" != "PASS" ]; then
    current="SLAM map did not become available for the selected frame."
    recommended=FIX_SLAM_PARAMS
  elif [ "${dyn_result}" != "PASS" ]; then
    current="Dynamic SLAM/Nav2/explore params were not generated."
    recommended=FIX_NAV2_PARAMS
  elif [ "${manual_result}" != "PASS" ]; then
    current="$(value "${manual}" root_cause "Manual goal did not pass.")"
    recommended=FIX_MANUAL_GOAL
  elif [ "${explore_result}" != "PASS" ]; then
    current="$(value "${explore}" root_cause "explore_lite did not pass.")"
    recommended=FIX_EXPLORE
  fi

  cat >"${FINAL_SUMMARY}" <<EOF
# Pose Search Visual Explore V5 Final Summary

Generated: $(date -Is)
run_dir=${RUN_DIR}
finalizer_reason=${reason}
interrupted=$([ "${INTERRUPTED}" = "1" ] && echo YES || echo NO)
safe_spawn_pose_search_v5=${safe}
selected_robot_x=${selected_x}
selected_robot_y=${selected_y}
selected_robot_z=${selected_z}
selected_robot_yaw=${selected_yaw}
tb3_pose_stable=${stable}
selected_robot_base_frame=${frame}
scan_topic=${scan}
odom_topic=${odom}
tf_chain_ready=${tf_ready}
map_topic=${map}
tf_map_base=${tf_map_base}
costmap_out_of_bounds=${costmap}
dynamic_params_v5=${dyn_result}
nav2_lifecycle_active=${nav2}
navigate_to_pose_action=${navigate}
rviz_started=$(value "${rviz}" rviz_started NOT_RUN)
manual_goal_result=${manual_result}
manual_goal_accepted=$(value "${manual}" manual_goal_accepted NOT_RUN)
nav2_plan_seen=$(value "${manual}" nav2_plan_seen NOT_RUN)
cmd_vel_nonzero_seen=$(value "${manual}" cmd_vel_nonzero_seen NOT_RUN)
odom_moved_distance_m=$(value "${manual}" odom_moved_distance_m NOT_RUN)
explore_lite_result=${explore_result}
frontier_generated=$(value "${explore}" frontier_generated NOT_RUN)
explore_goal_sent=$(value "${explore}" explore_goal_sent NOT_RUN)
explore_goal_accepted=$(value "${explore}" explore_goal_accepted NOT_RUN)
explore_odom_moved_distance_m=$(value "${explore}" odom_moved_distance_m NOT_RUN)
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
  GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/analyze_pose_search_v5_result.sh" "${RUN_DIR}" >"${RUN_DIR}/logs/analyze_pose_search_v5_result.log" 2>&1 || true
  GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/export_pose_search_visual_explore_v5_package.sh" "${RUN_DIR}" >"${RUN_DIR}/logs/export_pose_search_visual_explore_v5_package.log" 2>&1 || true
}

trap 'ABORT_REQUESTED=1; INTERRUPTED=1; cleanup_children; finalize INTERRUPTED; exit 130' INT
trap 'ABORT_REQUESTED=1; cleanup_children; finalize TERMINATED; exit 143' TERM
trap 'cleanup_children; finalize EXIT' EXIT

write_stage pipeline STARTED "run_dir=${RUN_DIR}"
export GROUND_EXPLORE_MAX_CANDIDATES="${GROUND_EXPLORE_MAX_CANDIDATES:-1}"
if [ "${GROUND_EXPLORE_ENABLE_POSE_SEARCH:-0}" != "1" ]; then
  export GROUND_EXPLORE_MAX_CANDIDATES=1
fi
run_stage safe_spawn_pose_search_v5 300 "${RUN_DIR}/logs/search_safe_tb3_spawn_pose_v5_stdout.log" env GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" GROUND_EXPLORE_MAX_CANDIDATES="${GROUND_EXPLORE_MAX_CANDIDATES}" GROUND_EXPLORE_ENABLE_POSE_SEARCH="${GROUND_EXPLORE_ENABLE_POSE_SEARCH:-0}" bash "${ROOT}/scripts/search_safe_tb3_spawn_pose_v5.sh" || true

safe="$(value "${RUN_DIR}/safe_spawn_pose_search_v5_summary.md" safe_spawn_pose_search_v5 FAIL)"
if [ "${ABORT_REQUESTED}" = "1" ]; then
  write_stage pipeline FAIL "abort_requested"
elif [ "${safe}" = "PASS" ]; then
  frame="$(value "${RUN_DIR}/safe_spawn_pose_search_v5_summary.md" best_selected_robot_base_frame NONE)"
  run_stage dynamic_params_v5 30 "${RUN_DIR}/logs/generate_dynamic_params_v5_stdout.log" env GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" SELECTED_ROBOT_BASE_FRAME="${frame}" bash "${ROOT}/scripts/generate_dynamic_slam_nav2_explore_params_v5.sh" "${frame}" || true
  best_x="$(value "${RUN_DIR}/safe_spawn_pose_search_v5_summary.md" best_robot_x 0.0)"
  best_y="$(value "${RUN_DIR}/safe_spawn_pose_search_v5_summary.md" best_robot_y 0.0)"
  best_z="$(value "${RUN_DIR}/safe_spawn_pose_search_v5_summary.md" best_robot_z 0.01)"
  best_yaw="$(value "${RUN_DIR}/safe_spawn_pose_search_v5_summary.md" best_robot_yaw 0.0)"
  GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/stop_ground_explore_host_processes.sh" >"${RUN_DIR}/logs/restart_core_after_search_stop.log" 2>&1 || true
  source "${ROOT}/scripts/env_ground_explore_host_final.sh" >"${RUN_DIR}/logs/restart_core_after_search_env.log" 2>&1 || true
  export ROS_LOG_DIR="${RUN_DIR}/ros-log"
  ros2 launch "${ROOT}/launch/tb3_simulation_center_spawn_v4.launch.py" \
    slam:=True headless:=False use_rviz:=False \
    robot_x:="${best_x}" robot_y:="${best_y}" robot_z:="${best_z}" robot_yaw:="${best_yaw}" \
    params_file:="${ROOT}/config/nav2_v5_dynamic_params.yaml" \
    slam_params_file:="${ROOT}/config/slam_toolbox_v5_dynamic.yaml" \
    >"${RUN_DIR}/logs/restarted_dynamic_core_v5.log" 2>&1 &
  restarted_pid="$!"
  record_child "${restarted_pid}"
  echo "${restarted_pid}" >"${RUN_DIR}/restarted_dynamic_core_v5.pid"
  for i in $(seq 1 18); do
    [ "${ABORT_REQUESTED}" = "1" ] && break
    sleep 10
    GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" timeout 45 bash "${ROOT}/scripts/snapshot_host_ros_graph_final.sh" >"${RUN_DIR}/logs/restarted_dynamic_core_snapshot_${i}.log" 2>&1 || true
    GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/discover_tb3_tf_frames_v5.sh" >"${RUN_DIR}/logs/restarted_dynamic_core_tf_${i}.log" 2>&1 || true
    if grep -q '^host_ros_graph_ready_for_manual_goal=PASS' "${RUN_DIR}/host_ros_graph_snapshot_final.md" 2>/dev/null; then
      break
    fi
  done
  run_stage rviz_only_v5 75 "${RUN_DIR}/logs/rviz_only_v5_stdout.log" env GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/host_run_rviz_only_v4.sh" || true
  run_stage manual_goal_v5 150 "${RUN_DIR}/logs/manual_goal_v5_stdout.log" env GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/host_run_manual_goal_v4.sh" || true
  manual_result="$(value "${RUN_DIR}/manual_goal_v4_summary.md" manual_goal_v4 NOT_RUN)"
  if [ "${manual_result}" = "PASS" ]; then
    run_stage explore_lite_v5 260 "${RUN_DIR}/logs/explore_lite_v5_stdout.log" env GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/host_run_explore_lite_v4.sh" || true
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
  cat >"${RUN_DIR}/dynamic_params_v5_summary.md" <<EOF
dynamic_params_v5=FAIL
root_cause=Safe spawn pose search did not pass.
EOF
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
root_cause=Safe spawn pose search did not pass.
EOF
  cat >"${RUN_DIR}/explore_lite_v4_summary.md" <<EOF
explore_lite_v4=NOT_RUN
frontier_generated=NOT_RUN
explore_goal_sent=NOT_RUN
explore_goal_accepted=NOT_RUN
odom_moved_distance_m=NOT_RUN
root_cause=Safe spawn pose search did not pass.
EOF
fi

write_stage pipeline PASS "normal_tail_reached"
finalize NORMAL
cat "${FINAL_SUMMARY}" 2>/dev/null || true
