#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LATEST="${ROOT}/test-log/latest"
SUMMARY="${LATEST}/NAV2_NONBLOCKING_LIFECYCLE_MANUAL_EXPLORE_V8_8_FINAL_SUMMARY.md"
PARAMS="${LATEST}/nav2_v8_8_runtime_params.yaml"
NAV2_LOG="${LATEST}/logs/nav2_launch_v8_8.log"
RVIZ_LOG="${LATEST}/logs/rviz_v8_8.log"
CONSOLE="${LATEST}/console_v8_8.log"
REPORT="${ROOT}/reports/V8_9_AUDIT_V8_8_NAV2_PARAMS_AND_RVIZ_CRASH.md"
mkdir -p "${ROOT}/reports"

grep_yesno() {
  local pattern="$1"; shift
  if grep -Eiq "${pattern}" "$@" 2>/dev/null; then echo YES; else echo NO; fi
}
field() {
  local key="$1" default="${2:-UNKNOWN}"
  local val
  val="$(grep -h "^${key}=" "${SUMMARY}" 2>/dev/null | tail -1 | cut -d= -f2- || true)"
  [ -n "${val}" ] && echo "${val}" || echo "${default}"
}

v8_8_stable_lock_pass="$([ "$(field stable_lock FAIL)" = PASS ] && echo YES || echo NO)"
v8_8_map_odom_pass="$([ "$(field map_odom_ready FAIL)" = PASS ] && echo YES || echo NO)"
v8_8_nav2_background_start="$(field nav2_background_start UNKNOWN)"
controller_server_crashed="$(grep_yesno 'controller_server.*process has died|process\[controller_server|Lifecycle node controller_server' "${NAV2_LOG}" "${LATEST}"/ros-log/*controller_server*.log)"
no_critics_defined_for_followpath="$(grep_yesno 'No critics defined for FollowPath|Couldn.t load critics' "${NAV2_LOG}" "${LATEST}"/ros-log/*controller_server*.log)"
rviz_segfault_seen="$(grep_yesno '段错误|Segmentation fault|core dumped|核心已转储|segfault' "${CONSOLE}" "${RVIZ_LOG}")"

params_missing_controller_plugins=YES
params_missing_followpath_plugin=YES
params_missing_followpath_critics=YES
params_missing_dwb_critic_params=YES
if [ -r "${PARAMS}" ]; then
  grep -Eq 'controller_plugins:' "${PARAMS}" && params_missing_controller_plugins=NO
  grep -Eq 'FollowPath:|FollowPath.plugin|plugin:.*DWBLocalPlanner' "${PARAMS}" && params_missing_followpath_plugin=NO
  grep -Eq 'critics:.*RotateToGoal|critics:' "${PARAMS}" && params_missing_followpath_critics=NO
  grep -Eq 'BaseObstacle.scale|PathDist.scale|GoalDist.scale|RotateToGoal.scale' "${PARAMS}" && params_missing_dwb_critic_params=NO
fi
nav2_params_root_cause=NO
[ "${no_critics_defined_for_followpath}" = YES ] && [ "${params_missing_followpath_critics}" = YES ] && nav2_params_root_cause=YES
rviz_crash_should_be_nonfatal=YES
interrupted_nav2_ready="$([ "$(field interrupted NO)" = YES ] && [ "$(field last_stage UNKNOWN)" = nav2_ready_check ] && echo YES || echo NO)"
manual_explore_skip=NO
if [ "$(field manual_goal_test UNKNOWN)" = SKIP ] || [ "$(field explore_lite_test UNKNOWN)" = SKIP ]; then
  manual_explore_skip=YES
fi

cat >"${REPORT}" <<EOF
# V8.9 Audit V8.8 Nav2 Params And RViz Crash

generated_at=$(date -Is)

V8_9_AUDIT_V8_8_NAV2_PARAMS_AND_RVIZ_CRASH_SUMMARY
root=${ROOT}
v8_8_stable_lock_pass=${v8_8_stable_lock_pass}
v8_8_map_odom_pass=${v8_8_map_odom_pass}
v8_8_nav2_background_start=${v8_8_nav2_background_start}
controller_server_crashed=${controller_server_crashed}
no_critics_defined_for_followpath=${no_critics_defined_for_followpath}
v8_8_params_missing_controller_plugins=${params_missing_controller_plugins}
v8_8_params_missing_followpath_plugin=${params_missing_followpath_plugin}
v8_8_params_missing_followpath_critics=${params_missing_followpath_critics}
v8_8_params_missing_dwb_critic_params=${params_missing_dwb_critic_params}
nav2_params_root_cause=${nav2_params_root_cause}
rviz_segfault_seen=${rviz_segfault_seen}
rviz_crash_should_be_nonfatal=${rviz_crash_should_be_nonfatal}
v8_8_interrupted_in_nav2_ready_check=${interrupted_nav2_ready}
manual_or_explore_skipped=${manual_explore_skip}
v8_9_required=YES
EOF
cat "${REPORT}"
exit 0
