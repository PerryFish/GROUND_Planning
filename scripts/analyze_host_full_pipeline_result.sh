#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
RUN_DIR="${1:-${GROUND_EXPLORE_RUN_DIR:-${ROOT}/test-log/latest}}"
LATEST="${ROOT}/test-log/latest"
OUT="${RUN_DIR}/HOST_FULL_PIPELINE_FINAL_SUMMARY.md"

value_from() {
  local file="$1"
  local key="$2"
  grep -h "^${key}=" "${file}" 2>/dev/null | tail -1 | cut -d= -f2-
}

official="${RUN_DIR}/summaries/official_candidate_summary.md"
split="${RUN_DIR}/summaries/split_fallback_summary.md"
manual="${RUN_DIR}/summaries/manual_goal_summary.md"
explore="${RUN_DIR}/summaries/explore_lite_summary.md"

official_candidate_core_ready="$(value_from "${official}" official_candidate_core_ready)"
split_core_ready="$(value_from "${split}" split_core_ready)"
manual_goal_result="$(value_from "${manual}" manual_goal_result)"
explore_result="$(value_from "${explore}" explore_result)"
rviz_map_error="$(value_from "${official}" rviz_map_error)"
rviz_no_map_received="$(value_from "${official}" rviz_no_map_received)"
rviz_map_error_root="$(value_from "${official}" rviz_map_error_root)"

[ -n "${official_candidate_core_ready}" ] || official_candidate_core_ready=NOT_RUN
[ -n "${split_core_ready}" ] || split_core_ready=NOT_RUN
[ -n "${manual_goal_result}" ] || manual_goal_result=NOT_RUN
[ -n "${explore_result}" ] || explore_result=NOT_RUN
[ -n "${rviz_map_error}" ] || rviz_map_error=NO
[ -n "${rviz_no_map_received}" ] || rviz_no_map_received=NO
[ -n "${rviz_map_error_root}" ] || rviz_map_error_root=UNKNOWN

final_core_ready=FAIL
if [ "${official_candidate_core_ready}" = "PASS" ] || [ "${split_core_ready}" = "PASS" ]; then
  final_core_ready=PASS
fi

current_smallest_blocker="No blocker detected; run long validation."
recommended_next_fix=RUN_LONG_VALIDATION
if [ "${final_core_ready}" = "FAIL" ]; then
  case "${rviz_map_error_root}" in
    TB3_NOT_SPAWNED_OR_LASER_MISSING) recommended_next_fix=FIX_SPAWN; current_smallest_blocker="TurtleBot3 did not produce /scan, so RViz has no map source for SLAM." ;;
    DIFF_DRIVE_ODOM_MISSING) recommended_next_fix=FIX_SPAWN; current_smallest_blocker="Diff drive odom is missing after Gazebo startup." ;;
    ODOM_BASE_TF_MISSING) recommended_next_fix=FIX_ODOM_TF; current_smallest_blocker="odom to base_footprint TF is missing." ;;
    SLAM_MAP_NOT_PUBLISHED) recommended_next_fix=FIX_SLAM_MAP; current_smallest_blocker="SLAM did not publish /map." ;;
    MAP_ODOM_TF_MISSING) recommended_next_fix=FIX_MAP_ODOM_TF; current_smallest_blocker="/map exists but map to odom/base TF is missing." ;;
    NAV2_NOT_ACTIVE) recommended_next_fix=FIX_NAV2; current_smallest_blocker="Nav2 lifecycle is not active." ;;
    NAV2_ACTION_MISSING) recommended_next_fix=FIX_NAV2; current_smallest_blocker="/navigate_to_pose action is missing." ;;
    *) recommended_next_fix=FIX_SLAM_MAP; current_smallest_blocker="Core graph did not reach map/TF/Nav2 readiness." ;;
  esac
elif [ "${manual_goal_result}" != "PASS" ]; then
  recommended_next_fix=FIX_MANUAL_GOAL
  current_smallest_blocker="$(value_from "${manual}" root_cause)"
  [ -n "${current_smallest_blocker}" ] || current_smallest_blocker="Manual goal did not pass."
elif [ "${explore_result}" = "NOT_RUN" ]; then
  recommended_next_fix=FIX_EXPLORE_FRONTIER
  current_smallest_blocker="Manual goal passed but explore_lite was not run."
elif [ "${explore_result}" != "PASS" ]; then
  if [ "$(value_from "${explore}" frontier_generated)" != "PASS" ]; then
    recommended_next_fix=FIX_EXPLORE_FRONTIER
    current_smallest_blocker="explore_lite did not generate frontiers."
  elif [ "$(value_from "${explore}" explore_goal_sent)" != "PASS" ] || [ "$(value_from "${explore}" explore_goal_accepted)" != "PASS" ]; then
    recommended_next_fix=FIX_EXPLORE_GOAL
    current_smallest_blocker="explore_lite frontier exists, but goal send/accept is incomplete."
  else
    recommended_next_fix=FIX_MANUAL_GOAL
    current_smallest_blocker="$(value_from "${explore}" root_cause)"
    [ -n "${current_smallest_blocker}" ] || current_smallest_blocker="explore_lite did not move the robot enough."
  fi
fi

cat >"${OUT}" <<EOF
HOST_FULL_VISUAL_EXPLORE_PIPELINE_SUMMARY
workspace=${ROOT}
run_dir=${RUN_DIR}
ros_distro=humble
official_candidate_core_ready=${official_candidate_core_ready}
split_core_ready=${split_core_ready}
final_core_ready=${final_core_ready}
rviz_map_error=${rviz_map_error}
rviz_no_map_received=${rviz_no_map_received}
rviz_map_error_root=${rviz_map_error_root}
manual_goal_result=${manual_goal_result}
explore_result=${explore_result}
current_smallest_blocker=${current_smallest_blocker}
recommended_next_fix=${recommended_next_fix}
final_report=${ROOT}/reports/HOST_FULL_VISUAL_EXPLORE_PIPELINE_REPORT.md
host_package=${ROOT}/latest_host_full_visual_explore_package.tar.gz
debug_package=${ROOT}/latest_ground_explore_debug_package.tar.gz
EOF

if [ -e "${LATEST}" ]; then
  cp "${OUT}" "${LATEST}/HOST_FULL_PIPELINE_FINAL_SUMMARY.md" 2>/dev/null || true
fi

cat "${OUT}"
