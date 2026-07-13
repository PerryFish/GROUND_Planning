#!/usr/bin/env bash
set -euo pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4_merge_Mapping"
LOG_DIR="${ROOT}/merge_mapping_analysis/p3_ground_explore_readonly/logs"
mkdir -p "${LOG_DIR}"
{
  echo "nav2_shadow_validation=NOT_RUN"
  echo "nav2_full_stack_started=NO"
  echo "reason=P3A_goal_only_readonly_completed_before_full_Nav2_shadow; P4 owns Nav2 shadow planning validation"
} > "${LOG_DIR}/p3_nav2_shadow_status.env"
cat "${LOG_DIR}/p3_nav2_shadow_status.env"
