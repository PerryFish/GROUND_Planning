#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
RUN_DIR="${1:-${GROUND_EXPLORE_RUN_DIR:-${ROOT}/test-log/latest}}"
if [ -L "${RUN_DIR}" ]; then
  RUN_DIR="$(readlink -f "${RUN_DIR}")"
fi
LATEST="${ROOT}/test-log/latest"
mkdir -p "${RUN_DIR}" "${RUN_DIR}/summaries"
rm -f "${LATEST}"
ln -s "${RUN_DIR}" "${LATEST}"

FINAL_SUMMARY="${RUN_DIR}/HOST_FULL_PIPELINE_V2_FINAL_SUMMARY.md"

value_from_file() {
  local file="$1"
  local key="$2"
  grep -h "^${key}=" "${file}" 2>/dev/null | tail -1 | cut -d= -f2-
}
first_value() {
  local key="$1"
  shift
  local file value
  for file in "$@"; do
    value="$(value_from_file "${file}" "${key}")"
    if [ -n "${value}" ]; then
      echo "${value}"
      return 0
    fi
  done
  echo ""
}
last_snapshot() {
  ls -1t "${RUN_DIR}"/snapshots/snapshot_*.md "${RUN_DIR}"/host_ros_graph_snapshot_final.md 2>/dev/null | head -1
}

SNAP="$(last_snapshot)"
OFFICIAL="${RUN_DIR}/summaries/official_candidate_summary.md"
REPAIR="${RUN_DIR}/repair_tb3_body_tf_and_spawn_summary.md"
SPLIT="${RUN_DIR}/summaries/split_fallback_summary.md"
MANUAL="${RUN_DIR}/summaries/manual_goal_summary.md"
EXPLORE="${RUN_DIR}/summaries/explore_lite_summary.md"
STOP="${RUN_DIR}/stop_ground_explore_host_processes_summary.md"

env_real_home="$(grep -h '^env_real_home=' "${RUN_DIR}/logs/env_ground_explore_host_final.log" "${ROOT}/reports/U0_host_env_real_home_fix.md" 2>/dev/null | tail -1 | cut -d= -f2-)"
[ -n "${env_real_home}" ] || env_real_home=FAIL
port_11345_free_before_launch="$(first_value port_11345_free "${STOP}" "${SPLIT}")"
[ -n "${port_11345_free_before_launch}" ] || port_11345_free_before_launch=UNKNOWN
official_launch_started="$(first_value official_launch_started "${OFFICIAL}")"
[ -n "${official_launch_started}" ] || official_launch_started=UNKNOWN

rviz_open_likely="$( [ "$(first_value rviz_alive "${SNAP}" "${OFFICIAL}")" = "PASS" ] && echo YES || echo NO )"
gazebo_open_likely="$( [ "$(first_value gzclient_alive "${SNAP}" "${OFFICIAL}")" = "PASS" ] || [ "$(first_value gzserver_alive "${SNAP}" "${OFFICIAL}")" = "PASS" ] && echo YES || echo NO )"

map_topic="$(first_value map_topic "${SNAP}" "${REPAIR}" "${OFFICIAL}" "${SPLIT}")"
robot_description_topic="$(first_value robot_description_topic "${SNAP}" "${REPAIR}" "${OFFICIAL}" "${SPLIT}")"
joint_states_topic="$(first_value joint_states_topic "${SNAP}" "${REPAIR}" "${OFFICIAL}" "${SPLIT}")"
scan_topic="$(first_value scan_topic "${SNAP}" "${REPAIR}" "${OFFICIAL}" "${SPLIT}")"
odom_topic="$(first_value odom_topic "${SNAP}" "${REPAIR}" "${OFFICIAL}" "${SPLIT}")"
tf_odom_base_footprint="$(first_value tf_odom_base_footprint "${SNAP}" "${REPAIR}" "${OFFICIAL}" "${SPLIT}")"
tf_base_footprint_base_link="$(first_value tf_base_footprint_base_link "${SNAP}" "${REPAIR}" "${OFFICIAL}" "${SPLIT}")"
tf_map_odom="$(first_value tf_map_odom "${SNAP}" "${REPAIR}" "${OFFICIAL}" "${SPLIT}")"
tf_map_base="$(first_value tf_map_base "${SNAP}" "${REPAIR}" "${OFFICIAL}" "${SPLIT}")"
nav2_lifecycle_active="$(first_value nav2_lifecycle_active "${SNAP}" "${SPLIT}")"
navigate_to_pose_action="$(first_value navigate_to_pose_action "${SNAP}" "${SPLIT}")"

for var in map_topic robot_description_topic joint_states_topic scan_topic odom_topic tf_odom_base_footprint tf_base_footprint_base_link tf_map_odom tf_map_base nav2_lifecycle_active navigate_to_pose_action; do
  eval "[ -n \"\${${var}}\" ] || ${var}=FAIL"
done

detected_tf_root="$(first_value detected_root "${REPAIR}" "${OFFICIAL}")"
[ -n "${detected_tf_root}" ] || detected_tf_root=UNKNOWN
repair_tb3_body_tf_and_spawn="$(first_value repair_tb3_body_tf_and_spawn "${REPAIR}")"
[ -n "${repair_tb3_body_tf_and_spawn}" ] || repair_tb3_body_tf_and_spawn=NOT_RUN
fallback_split_used="$(first_value fallback_split_used "${OFFICIAL}")"
if [ -z "${fallback_split_used}" ]; then
  [ -r "${SPLIT}" ] && [ "$(value_from_file "${SPLIT}" split_core_ready)" != "NOT_RUN" ] && fallback_split_used=YES || fallback_split_used=NO
fi

core_ready=FAIL
if [ "${robot_description_topic}" = "PASS" ] &&
   [ "${joint_states_topic}" = "PASS" ] &&
   [ "${scan_topic}" = "PASS" ] &&
   [ "${odom_topic}" = "PASS" ] &&
   [ "${tf_odom_base_footprint}" = "PASS" ] &&
   [ "${tf_base_footprint_base_link}" = "PASS" ] &&
   [ "${map_topic}" = "PASS" ] &&
   [ "${tf_map_base}" = "PASS" ] &&
   [ "${nav2_lifecycle_active}" = "PASS" ] &&
   [ "${navigate_to_pose_action}" = "PASS" ]; then
  core_ready=PASS
fi

manual_goal_result="$(first_value host_manual_goal_final "${MANUAL}")"
[ -n "${manual_goal_result}" ] || manual_goal_result="$(first_value manual_goal_result "${MANUAL}")"
[ -n "${manual_goal_result}" ] || manual_goal_result=NOT_RUN
manual_goal_accepted="$(first_value manual_goal_accepted "${MANUAL}")"
[ -n "${manual_goal_accepted}" ] || manual_goal_accepted=NOT_RUN
nav2_plan_seen="$(first_value nav2_plan_seen "${MANUAL}")"
[ -n "${nav2_plan_seen}" ] || nav2_plan_seen=NOT_RUN
cmd_vel_nonzero_seen="$(first_value cmd_vel_nonzero_seen "${MANUAL}")"
[ -n "${cmd_vel_nonzero_seen}" ] || cmd_vel_nonzero_seen=NOT_RUN
odom_moved_distance_m="$(first_value odom_moved_distance_m "${MANUAL}")"
[ -n "${odom_moved_distance_m}" ] || odom_moved_distance_m=NOT_RUN

explore_result="$(first_value host_explore_lite_final "${EXPLORE}")"
[ -n "${explore_result}" ] || explore_result="$(first_value explore_result "${EXPLORE}")"
[ -n "${explore_result}" ] || explore_result=NOT_RUN
frontier_generated="$(first_value frontier_generated "${EXPLORE}")"
[ -n "${frontier_generated}" ] || frontier_generated=NOT_RUN
explore_goal_sent="$(first_value explore_goal_sent "${EXPLORE}")"
[ -n "${explore_goal_sent}" ] || explore_goal_sent=NOT_RUN
explore_goal_accepted="$(first_value explore_goal_accepted "${EXPLORE}")"
[ -n "${explore_goal_accepted}" ] || explore_goal_accepted=NOT_RUN
explore_odom_moved_distance_m="$(first_value odom_moved_distance_m "${EXPLORE}")"
[ -n "${explore_odom_moved_distance_m}" ] || explore_odom_moved_distance_m=NOT_RUN

rviz_fixed_frame_map_ok=UNKNOWN
[ "${map_topic}" = "PASS" ] && rviz_fixed_frame_map_ok=PASS
rviz_no_map_received=NO
[ "${map_topic}" = "FAIL" ] && rviz_no_map_received=YES

current_smallest_blocker="No blocker: ready for longer validation."
recommended_next_fix=RUN_LONG_VALIDATION
if [ "${env_real_home}" != "PASS" ]; then
  current_smallest_blocker="Host HOME is not /home/nuaa."
  recommended_next_fix=FIX_ENV_HOME
elif [ "${port_11345_free_before_launch}" = "FAIL" ]; then
  current_smallest_blocker="Gazebo master port 11345 is still occupied."
  recommended_next_fix=FIX_PORT_CONFLICT
elif [ "${scan_topic}" = "FAIL" ] || [ "${odom_topic}" = "FAIL" ]; then
  current_smallest_blocker="TurtleBot3 scan/odom topics are missing; spawn or Gazebo plugins are not complete."
  recommended_next_fix=FIX_SPAWN
elif [ "${robot_description_topic}" = "FAIL" ] || [ "${tf_base_footprint_base_link}" = "FAIL" ]; then
  current_smallest_blocker="robot_state_publisher/body fixed TF is missing."
  recommended_next_fix=FIX_ROBOT_STATE_PUBLISHER
elif [ "${tf_odom_base_footprint}" = "FAIL" ]; then
  current_smallest_blocker="Dynamic odom -> base_footprint TF is missing."
  recommended_next_fix=FIX_ODOM_TF
elif [ "${map_topic}" = "FAIL" ] || [ "${tf_map_odom}" = "FAIL" ] || [ "${tf_map_base}" = "FAIL" ]; then
  current_smallest_blocker="SLAM map or map-to-base TF is incomplete."
  recommended_next_fix=FIX_SLAM_MAP
elif [ "${nav2_lifecycle_active}" = "FAIL" ] || [ "${navigate_to_pose_action}" = "FAIL" ]; then
  current_smallest_blocker="Nav2 is not active or NavigateToPose action is missing."
  recommended_next_fix=FIX_NAV2
elif [ "${manual_goal_result}" != "PASS" ]; then
  current_smallest_blocker="Core is ready but manual Nav2 goal did not pass."
  recommended_next_fix=FIX_MANUAL_GOAL
elif [ "${explore_result}" != "PASS" ]; then
  current_smallest_blocker="Manual goal passed but explore_lite did not complete frontier/goal/motion."
  recommended_next_fix=FIX_EXPLORE
fi

cat >"${FINAL_SUMMARY}" <<EOF
# HOST FULL PIPELINE V2 FINAL SUMMARY

Generated: $(date -Is)
RUN_DIR=${RUN_DIR}

env_real_home=${env_real_home}
port_11345_free_before_launch=${port_11345_free_before_launch}
official_launch_started=${official_launch_started}
rviz_open_likely=${rviz_open_likely}
gazebo_open_likely=${gazebo_open_likely}
map_topic=${map_topic}
rviz_fixed_frame_map_ok=${rviz_fixed_frame_map_ok}
rviz_no_map_received=${rviz_no_map_received}
robot_description_topic=${robot_description_topic}
joint_states_topic=${joint_states_topic}
scan_topic=${scan_topic}
odom_topic=${odom_topic}
tf_odom_base_footprint=${tf_odom_base_footprint}
tf_base_footprint_base_link=${tf_base_footprint_base_link}
tf_map_odom=${tf_map_odom}
tf_map_base=${tf_map_base}
detected_tf_root=${detected_tf_root}
repair_tb3_body_tf_and_spawn=${repair_tb3_body_tf_and_spawn}
fallback_split_used=${fallback_split_used}
core_ready=${core_ready}
nav2_lifecycle_active=${nav2_lifecycle_active}
navigate_to_pose_action=${navigate_to_pose_action}
manual_goal_result=${manual_goal_result}
manual_goal_accepted=${manual_goal_accepted}
nav2_plan_seen=${nav2_plan_seen}
cmd_vel_nonzero_seen=${cmd_vel_nonzero_seen}
odom_moved_distance_m=${odom_moved_distance_m}
explore_result=${explore_result}
frontier_generated=${frontier_generated}
explore_goal_sent=${explore_goal_sent}
explore_goal_accepted=${explore_goal_accepted}
explore_odom_moved_distance_m=${explore_odom_moved_distance_m}
current_smallest_blocker=${current_smallest_blocker}
recommended_next_fix=${recommended_next_fix}
EOF

cat "${FINAL_SUMMARY}"
