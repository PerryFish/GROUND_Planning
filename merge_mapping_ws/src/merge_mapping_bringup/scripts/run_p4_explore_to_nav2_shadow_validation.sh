#!/usr/bin/env bash
set -euo pipefail
ROOT="/home/nuaa/ZHY/Ground_Explore_v4_merge_Mapping"
LOG_DIR="${ROOT}/merge_mapping_analysis/p4_nav2_shadow/logs"
mkdir -p "${LOG_DIR}"
{
  echo "p4d_explore_to_nav2_shadow=NOT_RUN"
  echo "explore_lite_started=NO"
  echo "explore_goal_sent_to_nav2=NOT_RUN"
  echo "nav2_goal_accepted_from_explore=NOT_RUN"
  echo "reason=Optional P4D deferred until P4C full shadow stack is selected"
} > "${LOG_DIR}/p4d_explore_to_nav2_status.env"
cat "${LOG_DIR}/p4d_explore_to_nav2_status.env"
