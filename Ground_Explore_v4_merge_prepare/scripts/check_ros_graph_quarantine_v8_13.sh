#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
RUN_DIR="${GROUND_EXPLORE_RUN_DIR:-${ROOT}/test-log/latest}"
PHASE="before_gazebo"
while [ "$#" -gt 0 ]; do
  case "$1" in
    --run-dir) RUN_DIR="$2"; shift 2 ;;
    --phase) PHASE="$2"; shift 2 ;;
    *) shift ;;
  esac
done
if [ -L "${RUN_DIR}" ]; then RUN_DIR="$(readlink -f "${RUN_DIR}")"; fi
mkdir -p "${RUN_DIR}/snapshots"

DOMAIN="${ROS_DOMAIN_ID:-${GROUND_EXPLORE_ROS_DOMAIN_ID:-UNKNOWN}}"
OUT="${RUN_DIR}/graph_quarantine_${PHASE}_v8_13.md"
SNAP="${RUN_DIR}/snapshots/graph_quarantine_${PHASE}_v8_13.txt"
NODES="${RUN_DIR}/snapshots/ros_nodes_${PHASE}_v8_13.txt"
SERVICES="${RUN_DIR}/snapshots/ros_services_${PHASE}_v8_13.txt"
TOPICS="${RUN_DIR}/snapshots/ros_topics_${PHASE}_v8_13.txt"

ROS_DOMAIN_ID="${DOMAIN}" ROS_LOCALHOST_ONLY="${ROS_LOCALHOST_ONLY:-1}" timeout 8 ros2 node list >"${NODES}" 2>/dev/null || true
ROS_DOMAIN_ID="${DOMAIN}" ROS_LOCALHOST_ONLY="${ROS_LOCALHOST_ONLY:-1}" timeout 8 ros2 service list >"${SERVICES}" 2>/dev/null || true
ROS_DOMAIN_ID="${DOMAIN}" ROS_LOCALHOST_ONLY="${ROS_LOCALHOST_ONLY:-1}" timeout 8 ros2 topic list >"${TOPICS}" 2>/dev/null || true
{
  echo "# ROS Graph Quarantine ${PHASE} V8.13"
  echo "domain=${DOMAIN}"
  echo "nodes"
  cat "${NODES}"
  echo "services"
  cat "${SERVICES}"
  echo "topics"
  cat "${TOPICS}"
} >"${SNAP}"

pollution_re='controller_server|planner_server|bt_navigator|behavior_server|waypoint_follower|velocity_smoother|lifecycle_manager_navigation|slam_toolbox|map_saver|global_costmap|local_costmap|(^|/)gazebo|spawn_entity|delete_entity|robot_state_publisher|explore_lite|(^|/)explore($|/)'
stale_nav2_re='controller_server|planner_server|bt_navigator|behavior_server|waypoint_follower|velocity_smoother|lifecycle_manager_navigation|map_saver|global_costmap|local_costmap'
stale_slam_re='slam_toolbox'

nodes_empty=NO
services_empty=NO
topics_only_rosout_parameter_events=NO
stale_nav2=NO
stale_slam=NO
stale_gazebo=NO
spawn_service=FAIL
delete_service=FAIL
result=PASS
failure_class=NONE
spawn_required=NO
delete_required=NO
graph_pollution=NO

! grep -Eq '^/' "${NODES}" && nodes_empty=YES
! grep -Eq '^/' "${SERVICES}" && services_empty=YES
topic_unexpected="$(grep -E '^/' "${TOPICS}" 2>/dev/null | grep -Ev '^(/parameter_events|/rosout)$' || true)"
[ -z "${topic_unexpected}" ] && topics_only_rosout_parameter_events=YES

grep -Eiq "${stale_nav2_re}" "${NODES}" "${SERVICES}" "${TOPICS}" 2>/dev/null && stale_nav2=YES
grep -Eiq "${stale_slam_re}" "${NODES}" "${SERVICES}" "${TOPICS}" 2>/dev/null && stale_slam=YES
grep -Eiq '(^|/)gazebo|spawn_entity|delete_entity|get_model_list|pause_physics|unpause_physics|reset_world' "${NODES}" "${SERVICES}" 2>/dev/null && stale_gazebo=YES
grep -Fxq "/spawn_entity" "${SERVICES}" && spawn_service=PASS
grep -Fxq "/delete_entity" "${SERVICES}" && delete_service=PASS

if [ "${PHASE}" = "before_gazebo" ]; then
  if grep -Eiq "${pollution_re}" "${NODES}" "${SERVICES}" "${TOPICS}" 2>/dev/null; then
    graph_pollution=YES
    result=FAIL
    failure_class=GRAPH_POLLUTION_BEFORE_GAZEBO
  fi
elif [ "${PHASE}" = "after_gazebo" ]; then
  spawn_required=YES
  delete_required=YES
  if [ "${spawn_service}" != PASS ] || [ "${delete_service}" != PASS ]; then
    result=FAIL
    failure_class=SPAWN_DELETE_SERVICE_UNAVAILABLE
  elif [ "${stale_nav2}" = YES ] || [ "${stale_slam}" = YES ]; then
    graph_pollution=YES
    result=FAIL
    failure_class=GRAPH_POLLUTION_AFTER_GAZEBO
  fi
else
  result=FAIL
  failure_class=UNKNOWN_QUARANTINE_PHASE
fi

cat >"${OUT}" <<EOF
# ROS Graph Quarantine ${PHASE} V8.13

generated_at=$(date -Is)
ros_domain_id=${DOMAIN}
graph_quarantine_phase=${PHASE}
graph_quarantine_before_gazebo=$([ "${PHASE}" = "before_gazebo" ] && echo "${result}" || echo SKIP)
graph_quarantine_after_gazebo=$([ "${PHASE}" = "after_gazebo" ] && echo "${result}" || echo SKIP)
spawn_delete_required_in_before_gazebo=NO
spawn_service_required=${spawn_required}
delete_service_required=${delete_required}
stale_nav2_services_seen=${stale_nav2}
stale_slam_services_seen=${stale_slam}
stale_gazebo_services_seen=${stale_gazebo}
clean_graph_empty_ok=YES
nodes_empty=${nodes_empty}
services_empty=${services_empty}
topics_only_rosout_parameter_events=${topics_only_rosout_parameter_events}
spawn_service_snapshot=${spawn_service}
delete_service_snapshot=${delete_service}
graph_pollution=${graph_pollution}
failure_class=${failure_class}
snapshot=${SNAP}
EOF
cat "${OUT}"
[ "${result}" = PASS ]
