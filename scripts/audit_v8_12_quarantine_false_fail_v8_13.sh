#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LATEST="${ROOT}/test-log/latest"
SUMMARY="${LATEST}/GRAPH_QUARANTINE_ROBUST_GAZEBO_FAST_EXPLORE_V8_12_FINAL_SUMMARY.md"
CONSOLE="${LATEST}/console_v8_12.log"
QMD="${LATEST}/graph_quarantine_before_gazebo_v8_12.md"
SNAP="${LATEST}/snapshots/graph_quarantine_before_gazebo_v8_12.txt"
NODES="${LATEST}/snapshots/ros_nodes_before_gazebo_v8_12.txt"
SERVICES="${LATEST}/snapshots/ros_services_before_gazebo_v8_12.txt"
TOPICS="${LATEST}/snapshots/ros_topics_before_gazebo_v8_12.txt"
REPORT="${ROOT}/reports/V8_13_AUDIT_V8_12_QUARANTINE_FALSE_FAIL.md"
mkdir -p "${ROOT}/reports"

getv() {
  local f="$1" k="$2" d="${3:-UNKNOWN}" v
  v="$(grep -h "^${k}=" "${f}" 2>/dev/null | tail -1 | cut -d= -f2- || true)"
  [ -n "${v}" ] && echo "${v}" || echo "${d}"
}
only_ros_topics() {
  local f="$1" topics unexpected
  [ -r "${f}" ] || return 1
  topics="$(grep -E '^/' "${f}" 2>/dev/null || true)"
  unexpected="$(printf '%s\n' "${topics}" | grep -Ev '^(/parameter_events|/rosout)$' || true)"
  [ -z "${unexpected}" ]
}
empty_ros_list() {
  local f="$1"
  [ -r "${f}" ] || return 1
  ! grep -Eq '^/' "${f}"
}

v8_12_selected_domain="$(getv "${SUMMARY}" selected_ros_domain_id "$(getv "${LATEST}/selected_ros_domain_v8_12.env" selected_ros_domain_id UNKNOWN)")"
before_nodes_empty=NO
before_services_empty=NO
before_only_rosout_parameter_events=NO
stale_nav2=NO
stale_slam=NO
stale_gazebo=NO
spawn_delete_required_bug=NO
quarantine_false_fail_confirmed=NO
v8_12_reached_start_gazebo=NO

empty_ros_list "${NODES}" && before_nodes_empty=YES
empty_ros_list "${SERVICES}" && before_services_empty=YES
only_ros_topics "${TOPICS}" && before_only_rosout_parameter_events=YES
grep -Eiq 'controller_server|planner_server|bt_navigator|behavior_server|waypoint_follower|velocity_smoother|lifecycle_manager_navigation|global_costmap|local_costmap|map_saver' "${NODES}" "${SERVICES}" "${SNAP}" 2>/dev/null && stale_nav2=YES
grep -Eiq 'slam_toolbox' "${NODES}" "${SERVICES}" "${SNAP}" 2>/dev/null && stale_slam=YES
grep -Eiq '(^|/)gazebo|/spawn_entity|/delete_entity|get_model_list|pause_physics|unpause_physics|reset_world' "${NODES}" "${SERVICES}" 2>/dev/null && stale_gazebo=YES
if [ "$(getv "${QMD}" spawn_service_snapshot UNKNOWN)" = "FAIL" ] && [ "$(getv "${QMD}" delete_service_snapshot UNKNOWN)" = "FAIL" ] && [ "$(getv "${QMD}" failure_class UNKNOWN)" = "GRAPH_POLLUTION_BEFORE_GAZEBO" ]; then
  spawn_delete_required_bug=YES
fi
grep -q '\[V8\.12\]\[STAGE_START\] start_gazebo' "${CONSOLE}" 2>/dev/null && v8_12_reached_start_gazebo=YES
if [ "${before_nodes_empty}" = YES ] && [ "${before_services_empty}" = YES ] && [ "${before_only_rosout_parameter_events}" = YES ] && [ "${stale_nav2}" = NO ] && [ "${stale_slam}" = NO ] && [ "${stale_gazebo}" = NO ] && [ "$(getv "${QMD}" graph_quarantine_before_gazebo UNKNOWN)" = "FAIL" ]; then
  quarantine_false_fail_confirmed=YES
fi

cat >"${REPORT}" <<EOF
# V8.13 Audit: V8.12 Quarantine False Fail

generated_at=$(date -Is)

Evidence files:
- ${SUMMARY}
- ${CONSOLE}
- ${QMD}
- ${SNAP}
- ${NODES}
- ${SERVICES}
- ${TOPICS}

V8_13_AUDIT_V8_12_QUARANTINE_FALSE_FAIL_SUMMARY
root=${ROOT}
v8_12_selected_domain=${v8_12_selected_domain}
before_gazebo_nodes_empty=${before_nodes_empty}
before_gazebo_services_empty=${before_services_empty}
before_gazebo_only_rosout_parameter_events=${before_only_rosout_parameter_events}
stale_nav2_before_gazebo=${stale_nav2}
stale_slam_before_gazebo=${stale_slam}
stale_gazebo_before_gazebo=${stale_gazebo}
spawn_delete_required_before_gazebo_bug=${spawn_delete_required_bug}
quarantine_false_fail_confirmed=${quarantine_false_fail_confirmed}
v8_12_reached_start_gazebo=${v8_12_reached_start_gazebo}
v8_13_required=YES
EOF
cat "${REPORT}"
