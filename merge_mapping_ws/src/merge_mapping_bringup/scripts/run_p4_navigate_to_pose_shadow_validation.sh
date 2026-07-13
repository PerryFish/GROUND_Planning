#!/usr/bin/env bash
set -euo pipefail
ROOT="/home/nuaa/ZHY/Ground_Explore_v4_merge_Mapping"
LOG_DIR="${ROOT}/merge_mapping_analysis/p4_nav2_shadow/logs"
mkdir -p "${LOG_DIR}"
{
  echo "p4c_navigate_to_pose_shadow=NOT_RUN"
  echo "bt_navigator_started=NO"
  echo "controller_server_started=NO"
  echo "navigate_to_pose_action_available=FAIL"
  echo "navigate_to_pose_goal_sent=FAIL"
  echo "navigate_to_pose_goal_accepted=FAIL"
  echo "planning_activity_detected=FAIL"
  echo "cmd_vel_shadow_used=NO"
  echo "reason=P4B_planner_only_is_default; full NavigateToPose shadow is deferred"
} > "${LOG_DIR}/p4c_navigate_to_pose_status.env"
cat "${LOG_DIR}/p4c_navigate_to_pose_status.env"
