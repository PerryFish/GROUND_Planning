#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LATEST="${ROOT}/test-log/latest"
RUN_DIR="${1:-${GROUND_EXPLORE_RUN_DIR:-${LATEST}}}"
if [ -L "${RUN_DIR}" ]; then RUN_DIR="$(readlink -f "${RUN_DIR}")"; fi
mkdir -p "${RUN_DIR}"
SUMMARY="${RUN_DIR}/pose_search_v5_analysis.md"
FINAL="${RUN_DIR}/POSE_SEARCH_VISUAL_EXPLORE_V5_FINAL_SUMMARY.md"
SEARCH="${RUN_DIR}/safe_spawn_pose_search_v5_summary.md"
TF="${RUN_DIR}/tf_frame_discovery_v5_summary.md"
POSE="${RUN_DIR}/tb3_pose_stability_v5_summary.md"

value() {
  local file="$1" key="$2" default="${3:-UNKNOWN}" got
  got="$(grep -h "^${key}=" "${file}" 2>/dev/null | tail -1 | cut -d= -f2-)"
  [ -n "${got}" ] && echo "${got}" || echo "${default}"
}

safe_spawn_pose_search_v5="$(value "${SEARCH}" safe_spawn_pose_search_v5 "$(value "${FINAL}" safe_spawn_pose_search_v5 FAIL)")"
selected_robot_base_frame="$(value "${TF}" selected_robot_base_frame "$(value "${FINAL}" selected_robot_base_frame NONE)")"
tb3_pose_stable="$(value "${POSE}" tb3_pose_stable "$(value "${FINAL}" tb3_pose_stable UNKNOWN)")"
tf_chain_ready="$(value "${TF}" tf_chain_ready "$(value "${FINAL}" tf_chain_ready FAIL)")"
current_smallest_blocker="$(value "${FINAL}" current_smallest_blocker UNKNOWN)"
recommended_next_fix="$(value "${FINAL}" recommended_next_fix UNKNOWN)"

detected_root=UNKNOWN
if [ "${safe_spawn_pose_search_v5}" = "FAIL" ]; then
  detected_root=SAFE_SPAWN_NOT_FOUND
elif [ "${tb3_pose_stable}" = "FAIL" ]; then
  detected_root=ROBOT_PHYSICS_UNSTABLE
elif [ "${selected_robot_base_frame}" = "NONE" ] || [ "${tf_chain_ready}" != "PASS" ]; then
  detected_root=TF_FRAME_NOT_READY
elif [ "${recommended_next_fix}" = "FIX_SLAM_PARAMS" ]; then
  detected_root=SLAM_PARAMS_OR_MAP_TF
elif [ "${recommended_next_fix}" = "FIX_NAV2_PARAMS" ]; then
  detected_root=NAV2_PARAMS
elif [ "${recommended_next_fix}" = "FIX_MANUAL_GOAL" ]; then
  detected_root=MANUAL_GOAL
elif [ "${recommended_next_fix}" = "FIX_EXPLORE" ]; then
  detected_root=EXPLORE
elif [ "${recommended_next_fix}" = "RUN_LONG_VALIDATION" ]; then
  detected_root=READY
fi

cat >"${SUMMARY}" <<EOF
# Pose Search V5 Analysis

Generated: $(date -Is)
run_dir=${RUN_DIR}

safe_spawn_pose_search_v5=${safe_spawn_pose_search_v5}
tb3_pose_stable=${tb3_pose_stable}
selected_robot_base_frame=${selected_robot_base_frame}
tf_chain_ready=${tf_chain_ready}
detected_root=${detected_root}
current_smallest_blocker=${current_smallest_blocker}
recommended_next_fix=${recommended_next_fix}
EOF
cat "${SUMMARY}"
