#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LATEST="${ROOT}/test-log/latest"
RUN_DIR="${1:-${GROUND_EXPLORE_RUN_DIR:-${LATEST}}}"
if [ -L "${RUN_DIR}" ]; then RUN_DIR="$(readlink -f "${RUN_DIR}")"; fi
mkdir -p "${RUN_DIR}" "${ROOT}/reports"
SUMMARY="${RUN_DIR}/SINGLE_STABLE_VISUAL_EXPLORE_V6_FINAL_SUMMARY.md"
ANALYSIS="${RUN_DIR}/single_stable_visual_explore_v6_analysis.md"

getv() {
  local key="$1" default="${2:-UNKNOWN}" got
  got="$(grep -h "^${key}=" "${SUMMARY}" 2>/dev/null | tail -1 | cut -d= -f2-)"
  [ -n "${got}" ] && echo "${got}" || echo "${default}"
}

core_ready="$(getv core_ready FAIL)"
spawn_evidence="$(getv spawn_evidence FAIL)"
scan_topic="$(getv scan_topic FAIL)"
odom_topic="$(getv odom_topic FAIL)"
frame="$(getv selected_robot_base_frame NONE)"
pose_stability="$(getv pose_stability UNKNOWN)"
map_topic="$(getv map_topic FAIL)"
nav2="$(getv nav2_lifecycle_active FAIL)"
navigate="$(getv navigate_to_pose_action FAIL)"
manual="$(getv manual_goal_result NOT_RUN)"
explore="$(getv explore_lite_result NOT_RUN)"

detected_root=UNKNOWN
recommended_next_fix=RUN_LONG_VALIDATION
if [ "${spawn_evidence}" != "PASS" ]; then
  detected_root=SPAWN_RUNTIME_NOT_CONFIRMED
  recommended_next_fix=FIX_SPAWN
elif [ "${pose_stability}" = "FAIL" ]; then
  detected_root=ROBOT_PHYSICS_UNSTABLE
  recommended_next_fix=FIX_SPAWN
elif [ "${frame}" = "NONE" ]; then
  detected_root=TF_BASE_FRAME_NOT_DISCOVERED
  recommended_next_fix=FIX_TF_WAIT
elif [ "${map_topic}" != "PASS" ]; then
  detected_root=SLAM_MAP_NOT_READY
  recommended_next_fix=FIX_SLAM
elif [ "${nav2}" != "PASS" ] || [ "${navigate}" != "PASS" ]; then
  detected_root=NAV2_NOT_READY
  recommended_next_fix=FIX_NAV2
elif [ "${manual}" != "PASS" ]; then
  detected_root=MANUAL_GOAL_NOT_CONFIRMED
  recommended_next_fix=FIX_MANUAL_GOAL
elif [ "${explore}" != "PASS" ]; then
  detected_root=EXPLORE_NOT_CONFIRMED
  recommended_next_fix=FIX_EXPLORE
elif [ "${core_ready}" = "PASS" ]; then
  detected_root=READY_FOR_LONG_VALIDATION
fi

cat >"${ANALYSIS}" <<EOF
# Single Stable Visual Explore V6 Analysis

generated_at=$(date -Is)
run_dir=${RUN_DIR}
core_ready=${core_ready}
spawn_evidence=${spawn_evidence}
scan_topic=${scan_topic}
odom_topic=${odom_topic}
selected_robot_base_frame=${frame}
pose_stability=${pose_stability}
map_topic=${map_topic}
nav2_lifecycle_active=${nav2}
navigate_to_pose_action=${navigate}
manual_goal_result=${manual}
explore_lite_result=${explore}
detected_root=${detected_root}
recommended_next_fix=${recommended_next_fix}
EOF
cat "${ANALYSIS}"
