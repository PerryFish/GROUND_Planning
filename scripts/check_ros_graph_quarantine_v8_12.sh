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
OUT="${RUN_DIR}/graph_quarantine_${PHASE}_v8_12.md"
SNAP="${RUN_DIR}/snapshots/graph_quarantine_${PHASE}_v8_12.txt"
NODES="${RUN_DIR}/snapshots/ros_nodes_${PHASE}_v8_12.txt"
SERVICES="${RUN_DIR}/snapshots/ros_services_${PHASE}_v8_12.txt"
TOPICS="${RUN_DIR}/snapshots/ros_topics_${PHASE}_v8_12.txt"

ROS_DOMAIN_ID="${DOMAIN}" ROS_LOCALHOST_ONLY="${ROS_LOCALHOST_ONLY:-1}" timeout 8 ros2 node list >"${NODES}" 2>&1 || true
ROS_DOMAIN_ID="${DOMAIN}" ROS_LOCALHOST_ONLY="${ROS_LOCALHOST_ONLY:-1}" timeout 8 ros2 service list >"${SERVICES}" 2>&1 || true
ROS_DOMAIN_ID="${DOMAIN}" ROS_LOCALHOST_ONLY="${ROS_LOCALHOST_ONLY:-1}" timeout 8 ros2 topic list >"${TOPICS}" 2>&1 || true
{
  echo "# ROS Graph Quarantine ${PHASE} V8.12"
  echo "domain=${DOMAIN}"
  echo "nodes"
  cat "${NODES}"
  echo "services"
  cat "${SERVICES}"
  echo "topics"
  cat "${TOPICS}"
} >"${SNAP}"

dirty_before=NO
dirty_after=NO
stale_nav2=NO
stale_slam=NO
gazebo_services=NO
spawn_service=FAIL
delete_service=FAIL
failure_class=NONE

if grep -Eiq 'controller_server|planner_server|bt_navigator|lifecycle_manager_navigation|slam_toolbox|gazebo|spawn_entity|robot_state_publisher' "${SNAP}"; then
  dirty_before=YES
fi
if grep -Eiq 'controller_server|planner_server|bt_navigator|lifecycle_manager_navigation|map_saver|local_costmap|global_costmap' "${SNAP}"; then
  stale_nav2=YES
fi
if grep -Eiq 'slam_toolbox' "${SNAP}"; then stale_slam=YES; fi
if grep -Fxq "/spawn_entity" "${SERVICES}"; then spawn_service=PASS; gazebo_services=YES; fi
if grep -Fxq "/delete_entity" "${SERVICES}"; then delete_service=PASS; gazebo_services=YES; fi
if [ "${PHASE}" = "after_gazebo" ] && { [ "${stale_nav2}" = YES ] || [ "${stale_slam}" = YES ]; }; then
  dirty_after=YES
fi

result=PASS
if [ "${PHASE}" = "before_gazebo" ] && [ "${dirty_before}" = YES ]; then
  result=FAIL
  failure_class=GRAPH_POLLUTION_BEFORE_GAZEBO
elif [ "${PHASE}" = "after_gazebo" ] && [ "${dirty_after}" = YES ]; then
  result=FAIL
  failure_class=GRAPH_POLLUTION_AFTER_GAZEBO
fi

cat >"${OUT}" <<EOF
# ROS Graph Quarantine ${PHASE} V8.12

generated_at=$(date -Is)
ros_domain_id=${DOMAIN}
graph_quarantine_phase=${PHASE}
graph_quarantine_${PHASE}=${result}
graph_quarantine_before_gazebo=$([ "${PHASE}" = "before_gazebo" ] && echo "${result}" || echo SKIP)
graph_quarantine_after_gazebo=$([ "${PHASE}" = "after_gazebo" ] && echo "${result}" || echo SKIP)
graph_pollution_after_gazebo=$([ "${PHASE}" = "after_gazebo" ] && echo "${dirty_after}" || echo SKIP)
stale_nav2_services_before_stable_lock=${stale_nav2}
stale_slam_services_before_stable_lock=${stale_slam}
gazebo_services_seen=${gazebo_services}
spawn_service_snapshot=${spawn_service}
delete_service_snapshot=${delete_service}
failure_class=${failure_class}
snapshot=${SNAP}
EOF

cat "${OUT}"
[ "${result}" = PASS ]
