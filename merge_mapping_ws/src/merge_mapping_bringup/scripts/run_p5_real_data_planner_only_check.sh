#!/usr/bin/env bash
set -euo pipefail
ROOT="/home/nuaa/ZHY/Ground_Explore_v4_merge_Mapping"
LOG_DIR="${ROOT}/merge_mapping_analysis/p5_real_runtime/logs"
mkdir -p "${LOG_DIR}"
{
  echo "nav2_planner_only_real_data=NOT_RUN"
  echo "compute_path_action_available=FAIL"
  echo "compute_path_goal_sent=FAIL"
  echo "path_generated=FAIL"
  echo "path_pose_count=0"
  echo "path_frame=UNKNOWN"
  echo "path_crosses_occupied_cell=UNKNOWN"
  echo "reason=NO_REAL_OR_REPLAY_DATA_SOURCE_RUNNING"
} > "${LOG_DIR}/p5_real_data_planner_status.env"
cat "${LOG_DIR}/p5_real_data_planner_status.env"

