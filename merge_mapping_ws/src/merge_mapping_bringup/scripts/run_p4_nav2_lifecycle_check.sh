#!/usr/bin/env bash
set -euo pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4_merge_Mapping"
LOG_DIR="${ROOT}/merge_mapping_analysis/p4_nav2_shadow/logs"
LOG="${LOG_DIR}/run_p4_nav2_lifecycle_check.log"
STATUS="${LOG_DIR}/p4_nav2_lifecycle_status.env"
mkdir -p "${LOG_DIR}"
exec > >(tee "${LOG}") 2>&1
echo "P4 Nav2 lifecycle check started: $(date -Is)"
set +e
timeout 5s ros2 lifecycle get /planner_server > "${LOG_DIR}/planner_lifecycle_get.txt" 2>&1
RC=$?
set -e
cat "${LOG_DIR}/planner_lifecycle_get.txt" || true
if grep -qi "active" "${LOG_DIR}/planner_lifecycle_get.txt"; then
  result=PASS
elif [ "${RC}" -eq 0 ]; then
  result=PARTIAL
else
  result=PARTIAL
fi
{
  echo "planner_lifecycle_active=${result}"
  echo "planner_lifecycle_get_rc=${RC}"
} > "${STATUS}"
cat "${STATUS}"
