#!/usr/bin/env bash
set -euo pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4_merge_Mapping"
LOG_DIR="${ROOT}/merge_mapping_analysis/p3_ground_explore_readonly/logs"
LAUNCH_LOG="${LOG_DIR}/p3_goal_only_launch.log"
GOAL_STATUS="${LOG_DIR}/p3_action_goal_status.env"
LOG="${LOG_DIR}/run_p3_explore_topic_check.log"
STATUS="${LOG_DIR}/p3_explore_topic_status.env"
mkdir -p "${LOG_DIR}"

exec > >(tee "${LOG}") 2>&1
echo "P3 explore topic check started: $(date -Is)"
started=FAIL
consumed=FAIL
sent_goal=FAIL
if pgrep -f "explore_lite.*explore|/explore($| )" >/dev/null 2>&1; then
  started=PASS
elif grep -q "Waiting for costmap\\|Connected to move_base\\|Sending goal to move base\\|explore_node" "${LAUNCH_LOG}" 2>/dev/null; then
  started=PASS
fi
if grep -q "Waiting for costmap to become available, topic: /map\\|received full new map\\|Sending goal to move base" "${LAUNCH_LOG}" 2>/dev/null; then
  consumed=PASS
elif [ -f "${GOAL_STATUS}" ] && grep -q "explore_goal_captured=PASS" "${GOAL_STATUS}"; then
  consumed=PASS
fi
if [ -f "${GOAL_STATUS}" ] && grep -q "explore_goal_captured=PASS" "${GOAL_STATUS}"; then
  sent_goal=PASS
fi
{
  echo "p3_explore_lite_started=${started}"
  echo "p3_explore_consumed_map=${consumed}"
  echo "p3_explore_sent_goal=${sent_goal}"
} > "${STATUS}"
cat "${STATUS}"
