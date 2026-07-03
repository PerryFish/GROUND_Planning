#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LATEST="${ROOT}/test-log/latest"
SUMMARY="${LATEST}/EXPLORE_WATCHDOG_RETURN_HOME_V8_10_FINAL_SUMMARY.md"
READY_JSON="${LATEST}/nav2_ready_v8_10.json"
READY_MD="${LATEST}/nav2_ready_v8_10.md"
DIAG="${LATEST}/nav2_diagnosis_v8_10.md"
NAV2_LOG="${LATEST}/logs/nav2_launch_v8_10.log"
CONSOLE="${LATEST}/console_v8_10.log"
REPORT="${ROOT}/reports/V8_11_AUDIT_V8_10_LIFECYCLE_CONFLICT.md"
mkdir -p "${ROOT}/reports"

field() {
  local key="$1" default="${2:-UNKNOWN}" val
  val="$(grep -h "^${key}=" "${SUMMARY}" 2>/dev/null | tail -1 | cut -d= -f2- || true)"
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
grep_yesno() {
  local pattern="$1"; shift
  if grep -Eiq "${pattern}" "$@" 2>/dev/null; then echo YES; else echo NO; fi
}

stable="$([ "$(field stable_lock FAIL)" = PASS ] && echo YES || echo NO)"
map_odom="$([ "$(field map_odom_ready FAIL)" = PASS ] && echo YES || echo NO)"
params="$(field nav2_params_validation UNKNOWN)"
critics_loaded="$(grep_yesno 'Using critic \"RotateToGoal\"|Controller Server has FollowPath controllers available' "${NAV2_LOG}" "${DIAG}")"
no_critics="$(grep_yesno 'No critics defined for FollowPath' "${NAV2_LOG}" "${DIAG}")"
bt_conflict="$(grep_yesno 'No transition matching 1 found for current state active|Unable to start transition 1 from current state active' "${NAV2_LOG}" "${DIAG}" "${READY_MD}")"
lm_failed_bt="$(grep_yesno 'Failed to change state for node: bt_navigator' "${NAV2_LOG}" "${DIAG}")"
checker_attempt="$(json_field "${READY_JSON}" attempted_lifecycle_activation NO)"
duplicate_nodes="$(grep_yesno 'already been added to an executor|Publisher already registered|node.*already exists' "${NAV2_LOG}" "${DIAG}")"
manual_skip="$([ "$(field manual_goal_test SKIP)" = SKIP ] && echo YES || echo NO)"
manual_pass="$([ "$(field manual_goal_test SKIP)" = PASS ] || [ "$(field manual_goal_test SKIP)" = PARTIAL_MOTION_PASS ] && echo YES || echo NO)"
rviz_full="$(field rviz_full_crashed NO)"
rviz_light="$(field rviz_lightweight_started NO)"

cat >"${REPORT}" <<EOF
# V8.11 Audit V8.10 Lifecycle Conflict

generated_at=$(date -Is)

V8_11_AUDIT_V8_10_LIFECYCLE_CONFLICT_SUMMARY
root=${ROOT}
v8_10_stable_lock_pass=${stable}
v8_10_map_odom_pass=${map_odom}
v8_10_nav2_params_validation=${params}
followpath_critics_loaded=${critics_loaded}
no_critics_defined_seen=${no_critics}
bt_navigator_active_transition_conflict=${bt_conflict}
lifecycle_manager_failed_on_bt_navigator=${lm_failed_bt}
checker_attempted_lifecycle_activation=${checker_attempt}
controller_planner_inactive=$(grep_yesno 'controller_server.*inactive|planner_server.*inactive' "${READY_MD}" "${DIAG}")
bt_navigator_was_active=$(grep_yesno 'bt_navigator.*active|current state active' "${NAV2_LOG}" "${DIAG}" "${READY_MD}")
duplicate_nodes_warning=${duplicate_nodes}
v8_10_manual_goal_pass=${manual_pass}
manual_explore_return_home_not_reached=${manual_skip}
single_lifecycle_owner_required=YES
rviz_full_segfault=${rviz_full}
lightweight_rviz_started=${rviz_light}
v8_11_required=YES
EOF
cat "${REPORT}"
exit 0
