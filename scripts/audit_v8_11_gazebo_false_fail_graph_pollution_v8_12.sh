#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LATEST="${ROOT}/test-log/latest"
REPORT="${ROOT}/reports/V8_12_AUDIT_V8_11_GAZEBO_FALSE_FAIL_GRAPH_POLLUTION.md"
SUMMARY="${LATEST}/LIFECYCLE_SINGLE_OWNER_EXPLORE_RETURN_HOME_V8_11_FINAL_SUMMARY.md"
CONSOLE="${LATEST}/console_v8_11.log"
SERVICES="${LATEST}/ros_services_after_gazebo_v8_11.txt"
PRECLEAN_CSV="${LATEST}/self_safe_preclean_v8_5_killed_pids.csv"
PRECLEAN_SUMMARY="${LATEST}/self_safe_preclean_v8_5_summary.md"
mkdir -p "${ROOT}/reports"

has() { [ -r "$1" ] && grep -Eiq "$2" "$1"; }
has_fixed() { [ -r "$1" ] && grep -Fxq "$2" "$1"; }

v8_11_start_gazebo_fail=NO
gzserver_pid_seen=NO
gzclient_pid_seen=NO
spawn_entity_in_snapshot=NO
delete_entity_in_snapshot=NO
gazebo_gate_false_fail=NO
stale_nav2_services_seen=NO
stale_slam_services_seen=NO
ros_graph_pollution_before_stable_lock=NO
preclean_left_residue=UNKNOWN
v8_11_reached_stable_lock=NO
v8_11_rviz_started=NO
v8_11_nav2_manual_explore=NO

if has "${CONSOLE}" '\[V8\.11\]\[STAGE_FAIL\] start_gazebo|failure_class=GAZEBO_NOT_STARTED' || has "${SUMMARY}" '^failure_class=GAZEBO_NOT_STARTED$'; then
  v8_11_start_gazebo_fail=YES
fi
if has "${CONSOLE}" 'process_name=gzserver|gzserver_pid=[0-9]+' || has "${SUMMARY}" '^gzserver_pid='; then gzserver_pid_seen=YES; fi
if has "${CONSOLE}" 'process_name=gzclient|gzclient_pid=[0-9]+' || has "${SUMMARY}" '^gzclient_pid='; then gzclient_pid_seen=YES; fi
if has_fixed "${SERVICES}" "/spawn_entity"; then spawn_entity_in_snapshot=YES; fi
if has_fixed "${SERVICES}" "/delete_entity"; then delete_entity_in_snapshot=YES; fi
if [ "${v8_11_start_gazebo_fail}" = YES ] && [ "${spawn_entity_in_snapshot}" = YES ] && [ "${delete_entity_in_snapshot}" = YES ]; then
  gazebo_gate_false_fail=YES
fi
if has "${SERVICES}" '/controller_server|/planner_server|/bt_navigator|/lifecycle_manager_navigation|/local_costmap|/global_costmap|/map_saver'; then
  stale_nav2_services_seen=YES
fi
if has "${SERVICES}" '/slam_toolbox'; then stale_slam_services_seen=YES; fi
if [ "${stale_nav2_services_seen}" = YES ] || [ "${stale_slam_services_seen}" = YES ]; then
  ros_graph_pollution_before_stable_lock=YES
fi
if has "${CONSOLE}" '\[V8\.11\]\[STAGE_START\] stable_lock' || has "${SUMMARY}" '^stable_lock=PASS$'; then v8_11_reached_stable_lock=YES; fi
if has "${SUMMARY}" '^rviz_started=YES$' || has "${CONSOLE}" '\[STAGE_START\] start_rviz'; then v8_11_rviz_started=YES; fi
if has "${CONSOLE}" '\[STAGE_START\] (start_nav2|manual_goal|explore_lite)' || has "${SUMMARY}" '^manual_goal_test=(PASS|PARTIAL|FAIL)'; then v8_11_nav2_manual_explore=YES; fi

if [ -r "${PRECLEAN_CSV}" ] || [ -r "${PRECLEAN_SUMMARY}" ]; then
  preclean_left_residue=NO
  for pat in controller_server slam_toolbox lifecycle_manager_navigation; do
    if ! grep -Riq "${pat}" "${PRECLEAN_CSV}" "${PRECLEAN_SUMMARY}" 2>/dev/null; then
      preclean_left_residue=YES
    fi
  done
fi

cat >"${REPORT}" <<EOF
# V8.12 Audit: V8.11 Gazebo False Fail And ROS Graph Pollution

generated_at=$(date -Is)

Evidence files:
- ${SUMMARY}
- ${CONSOLE}
- ${SERVICES}
- ${PRECLEAN_CSV}
- ${PRECLEAN_SUMMARY}

V8_12_AUDIT_V8_11_GAZEBO_FALSE_FAIL_GRAPH_POLLUTION_SUMMARY
root=${ROOT}
v8_11_start_gazebo_fail=${v8_11_start_gazebo_fail}
gzserver_pid_seen=${gzserver_pid_seen}
gzclient_pid_seen=${gzclient_pid_seen}
spawn_entity_in_snapshot=${spawn_entity_in_snapshot}
delete_entity_in_snapshot=${delete_entity_in_snapshot}
gazebo_gate_false_fail=${gazebo_gate_false_fail}
ros_graph_pollution_before_stable_lock=${ros_graph_pollution_before_stable_lock}
stale_nav2_services_seen=${stale_nav2_services_seen}
stale_slam_services_seen=${stale_slam_services_seen}
preclean_left_residue=${preclean_left_residue}
v8_11_reached_stable_lock=${v8_11_reached_stable_lock}
v8_11_rviz_started=${v8_11_rviz_started}
v8_11_nav2_manual_explore=${v8_11_nav2_manual_explore}
v8_12_required=YES
EOF

cat "${REPORT}"
