#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LATEST="${ROOT}/test-log/latest"
SUMMARY="${LATEST}/NAV2_PARAMS_FIX_RVIZ_RECOVER_MANUAL_EXPLORE_V8_9_FINAL_SUMMARY.md"
MANUAL_JSON="${LATEST}/manual_goal_v8_9_result.json"
MANUAL_MD="${LATEST}/manual_goal_v8_9_summary.md"
NAV2_READY_JSON="${LATEST}/nav2_ready_v8_9.json"
EXPLORE_LOG="${LATEST}/logs/explore_lite_v8_9.log"
FRONTIER_SAMPLE="${LATEST}/logs/explore_lite_v8_9_frontier_sample.log"
PLAN_SAMPLE="${LATEST}/logs/explore_lite_v8_9_plan_sample.log"
EXPLORE_RUNTIME="${LATEST}/explore_lite_v8_9_runtime.yaml"
CONSOLE="${LATEST}/console_v8_9.log"
REPORT="${ROOT}/reports/V8_10_AUDIT_V8_9_EXPLORE_EXECUTION_AND_RETURN_HOME.md"
mkdir -p "${ROOT}/reports"

field() {
  local key="$1" default="${2:-UNKNOWN}" val
  val="$(grep -h "^${key}=" "${SUMMARY}" "${MANUAL_MD}" 2>/dev/null | tail -1 | cut -d= -f2- || true)"
  [ -n "${val}" ] && echo "${val}" || echo "${default}"
}
json_field() {
  python3 - "$1" "$2" "${3:-UNKNOWN}" <<'PY'
import json, sys
try:
    data=json.load(open(sys.argv[1], encoding="utf-8"))
    cur=data
    for p in sys.argv[2].split("."):
        cur=cur[p]
    print(cur)
except Exception:
    print(sys.argv[3])
PY
}
yesno_grep() {
  local pattern="$1"; shift
  if grep -Eiq "${pattern}" "$@" 2>/dev/null; then echo YES; else echo NO; fi
}

nav2_ready="$(json_field "${NAV2_READY_JSON}" nav2_ready "$(field nav2_ready UNKNOWN)")"
manual_goal_pass="$([ "$(field manual_goal_test FAIL)" = PASS ] && echo YES || echo NO)"
manual_path_seen="$([ "$(json_field "${MANUAL_JSON}" path_seen "$(field manual_path_seen FAIL)")" = PASS ] && echo YES || echo NO)"
manual_cmd_vel_seen="$([ "$(json_field "${MANUAL_JSON}" cmd_vel_nonzero_seen "$(field manual_cmd_vel_nonzero_seen FAIL)")" = PASS ] && echo YES || echo NO)"
manual_odom_distance="$(json_field "${MANUAL_JSON}" odom_distance_m "$(field manual_odom_distance_m 0)")"
explore_started="$([ "$(field explore_node_started FAIL)" = PASS ] && echo YES || echo NO)"
explore_heartbeat_long="$(yesno_grep 'HEARTBEAT.*explore_lite|stage=explore_lite elapsed=([1-9][0-9]{2,}|[6-9][0-9])' "${CONSOLE}")"
explore_frontier_seen=NO
[ -s "${FRONTIER_SAMPLE}" ] && explore_frontier_seen=YES
explore_plan_seen=NO
[ -s "${PLAN_SAMPLE}" ] && explore_plan_seen=YES
explore_cmd_vel_seen="$([ "$(field explore_cmd_vel_nonzero_count 0)" != "0" ] && echo YES || echo NO)"
explore_odom_distance="$(field explore_odom_distance_m 0)"
return_to_init=NO
if grep -Eiq 'return_to_init:[[:space:]]*true' "${EXPLORE_RUNTIME}" 2>/dev/null; then return_to_init=YES; fi
costmap_topic="$(grep -E 'costmap_topic:' "${EXPLORE_RUNTIME}" 2>/dev/null | tail -1 | awk '{print $2}')"
[ -n "${costmap_topic}" ] || costmap_topic=UNKNOWN
path_but_no_execute=NO
[ "${explore_plan_seen}" = YES ] && [ "${explore_cmd_vel_seen}" = NO ] && path_but_no_execute=YES

cat >"${REPORT}" <<EOF
# V8.10 Audit V8.9 Explore Execution And Return Home

generated_at=$(date -Is)

V8_10_AUDIT_V8_9_EXPLORE_EXECUTION_SUMMARY
root=${ROOT}
v8_9_stable_lock_pass=$([ "$(field stable_lock FAIL)" = PASS ] && echo YES || echo NO)
v8_9_nav2_params_validation=$(field nav2_params_validation UNKNOWN)
v8_9_nav2_ready=${nav2_ready}
v8_9_controller_server_active=$(field controller_server_active UNKNOWN)
v8_9_planner_server_active=$(field planner_server_active UNKNOWN)
v8_9_bt_navigator_active=$(field bt_navigator_active UNKNOWN)
v8_9_navigate_to_pose_action=$(field navigate_to_pose_action UNKNOWN)
v8_9_manual_goal_pass=${manual_goal_pass}
v8_9_manual_path_seen=${manual_path_seen}
v8_9_manual_cmd_vel_seen=${manual_cmd_vel_seen}
v8_9_manual_odom_distance=${manual_odom_distance}
v8_9_explore_started=${explore_started}
v8_9_explore_heartbeat_long=${explore_heartbeat_long}
v8_9_explore_frontier_seen=${explore_frontier_seen}
v8_9_explore_plan_seen=${explore_plan_seen}
v8_9_explore_cmd_vel_seen=${explore_cmd_vel_seen}
v8_9_explore_odom_distance=${explore_odom_distance}
explore_runtime_return_to_init=${return_to_init}
explore_runtime_costmap_topic=${costmap_topic}
path_but_robot_not_executing_evidence=${path_but_no_execute}
execution_watchdog_missing=YES
return_home_missing=YES
v8_10_required=YES
EOF
cat "${REPORT}"
exit 0
