#!/usr/bin/env bash
set -euo pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4_merge_Mapping"
LOG_DIR="${ROOT}/merge_mapping_analysis/p3_ground_explore_readonly/logs"
GOAL_LOG="${LOG_DIR}/nav2_shadow_goals.jsonl"
LOG="${LOG_DIR}/run_p3_action_goal_check.log"
STATUS="${LOG_DIR}/p3_action_goal_status.env"
mkdir -p "${LOG_DIR}"

exec > >(tee "${LOG}") 2>&1
echo "P3 action goal check started: $(date -Is)"
goal_count=0
if [ -f "${GOAL_LOG}" ]; then
  goal_count=$(grep -c '"accepted": true' "${GOAL_LOG}" || true)
fi
if [ "${goal_count}" -gt 0 ]; then
  last_goal="$(grep '"accepted": true' "${GOAL_LOG}" | tail -1)"
  frame="$(python3 -c 'import json,sys; d=json.loads(sys.argv[1]); print(d.get("frame_id","UNKNOWN"))' "${last_goal}")"
  x="$(python3 -c 'import json,sys; d=json.loads(sys.argv[1]); print(d.get("x","UNKNOWN"))' "${last_goal}")"
  y="$(python3 -c 'import json,sys; d=json.loads(sys.argv[1]); print(d.get("y","UNKNOWN"))' "${last_goal}")"
  in_map="$(python3 -c 'import json,sys; d=json.loads(sys.argv[1]); print(d.get("goal_in_map","UNKNOWN"))' "${last_goal}")"
  occupied="$(python3 -c 'import json,sys; d=json.loads(sys.argv[1]); print(d.get("goal_on_occupied_cell","UNKNOWN"))' "${last_goal}")"
  result=PASS
else
  frame=UNKNOWN
  x=UNKNOWN
  y=UNKNOWN
  in_map=UNKNOWN
  occupied=UNKNOWN
  result=FAIL
fi
{
  echo "p3_action_goal_check=${result}"
  echo "navigate_to_pose_action_available=${result}"
  echo "explore_goal_captured=${result}"
  echo "captured_goal_count=${goal_count}"
  echo "first_goal_frame=${frame}"
  echo "first_goal_x=${x}"
  echo "first_goal_y=${y}"
  echo "goal_in_map=${in_map}"
  echo "goal_on_occupied_cell=${occupied}"
} > "${STATUS}"
cat "${STATUS}"
