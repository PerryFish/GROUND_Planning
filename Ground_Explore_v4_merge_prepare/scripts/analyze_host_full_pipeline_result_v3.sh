#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LATEST="${ROOT}/test-log/latest"
RUN_DIR="${1:-${GROUND_EXPLORE_RUN_DIR:-${LATEST}}}"
if [ -L "${RUN_DIR}" ]; then
  RUN_DIR="$(readlink -f "${RUN_DIR}")"
fi
mkdir -p "${RUN_DIR}" "${ROOT}/reports"
SUMMARY="${RUN_DIR}/HOST_FULL_PIPELINE_V3_LOG_EVIDENCE_SUMMARY.md"
REPORT="${ROOT}/reports/V3_0_analyzer_log_evidence_fix.md"

all_logs="${RUN_DIR}/logs ${RUN_DIR}/ros-log ${RUN_DIR}/snapshots ${RUN_DIR}"
has_log() {
  local pattern="$1"
  rg -qi -- "${pattern}" ${all_logs} 2>/dev/null
}
value_from_file() {
  local key="$1"
  grep -Rhs "^${key}=" "${RUN_DIR}/snapshots" "${RUN_DIR}" 2>/dev/null | tail -1 | cut -d= -f2-
}

log_spawn_success="$(has_log 'SpawnEntity: Successfully spawned entity \[turtlebot3_waffle\]' && echo YES || echo NO)"
log_odom_advertised="$(has_log 'Advertise odometry on \[/odom\]' && echo YES || echo NO)"
log_odom_tf_published="$(has_log 'Publishing odom transforms between \[odom\] and \[base_footprint\]' && echo YES || echo NO)"
log_robot_state_publisher_segments=NO
if has_log 'robot_state_publisher.*got segment base_footprint' && has_log 'robot_state_publisher.*got segment base_link'; then
  log_robot_state_publisher_segments=YES
fi
log_nav2_managed_nodes_active="$(has_log 'Managed nodes are active' && echo YES || echo NO)"
log_costmap_out_of_bounds=NO
if has_log 'Robot is out of bounds of the costmap' || has_log 'Sensor origin .*out of map bounds'; then
  log_costmap_out_of_bounds=YES
fi
log_rviz_crash="$(has_log 'rviz2 process has died.*exit code -11|rviz2.*exit code -11' && echo YES || echo NO)"

spawn_pose_outside_costmap=NO
if [ "${log_costmap_out_of_bounds}" = "YES" ] && has_log 'Sensor origin at \(-2\.[0-9]+, -0\.[0-9]+\) is out of map bounds \(0\.00, 0\.00\) to \(4\.98, 4\.98\)'; then
  spawn_pose_outside_costmap=YES
elif [ "${log_costmap_out_of_bounds}" = "YES" ] && has_log 'Sensor origin at \(-'; then
  spawn_pose_outside_costmap=YES
fi

scan_topic="$(value_from_file scan_topic)"
odom_topic="$(value_from_file odom_topic)"
map_topic="$(value_from_file map_topic)"
tf_odom_base_footprint="$(value_from_file tf_odom_base_footprint)"
tf_map_base="$(value_from_file tf_map_base)"
[ -n "${scan_topic}" ] || scan_topic=UNKNOWN
[ -n "${odom_topic}" ] || odom_topic=UNKNOWN
[ -n "${map_topic}" ] || map_topic=UNKNOWN
[ -n "${tf_odom_base_footprint}" ] || tf_odom_base_footprint=UNKNOWN
[ -n "${tf_map_base}" ] || tf_map_base=UNKNOWN

detected_root=UNKNOWN
current_smallest_blocker="UNKNOWN"
recommended_next_fix=UNKNOWN
if [ "${spawn_pose_outside_costmap}" = "YES" ]; then
  detected_root=SPAWN_POSE_OUTSIDE_COSTMAP
  current_smallest_blocker="Robot spawned outside the initial map/costmap bounds."
  recommended_next_fix=FIX_CENTER_SPAWN
elif [ "${log_rviz_crash}" = "YES" ]; then
  detected_root=RVIZ_CRASH
  current_smallest_blocker="RViz crashed while tied to the core launch."
  recommended_next_fix=FIX_RVIZ
elif [ "${log_spawn_success}" = "YES" ] && [ "${log_odom_tf_published}" = "YES" ] && { [ "${tf_map_base}" = "FAIL" ] || [ "${tf_map_base}" = "UNKNOWN" ]; }; then
  detected_root=TF_NOT_STABLE
  current_smallest_blocker="Spawn and odom TF appeared in logs, but the map-to-base chain was not stable in snapshots."
  recommended_next_fix=FIX_TF
elif [ "${log_nav2_managed_nodes_active}" = "YES" ] && { [ "${tf_map_base}" = "FAIL" ] || [ "${tf_map_base}" = "UNKNOWN" ]; }; then
  detected_root=NAV2_STARTED_TOO_EARLY
  current_smallest_blocker="Nav2 became active before map/base TF was stable."
  recommended_next_fix=FIX_NAV2
elif ! has_log 'explore_lite|explore_node|frontier'; then
  detected_root=EXPLORE_NOT_STARTED
  current_smallest_blocker="explore_lite did not start or did not reach visible frontier logs."
  recommended_next_fix=FIX_EXPLORE
fi

if [ "${log_spawn_success}" = "YES" ] && [ "${log_odom_tf_published}" = "YES" ] && [ "${current_smallest_blocker}" = "TurtleBot3 scan/odom topics are missing; spawn or Gazebo plugins are not complete." ]; then
  current_smallest_blocker="Log evidence shows spawn and odom TF succeeded; use TF/costmap evidence as the blocker."
  recommended_next_fix=FIX_TF
fi

cat >"${SUMMARY}" <<EOF
# Host Full Pipeline V3 Log Evidence Summary

Generated: $(date -Is)
run_dir=${RUN_DIR}

log_spawn_success=${log_spawn_success}
log_odom_advertised=${log_odom_advertised}
log_odom_tf_published=${log_odom_tf_published}
log_robot_state_publisher_segments=${log_robot_state_publisher_segments}
log_nav2_managed_nodes_active=${log_nav2_managed_nodes_active}
log_costmap_out_of_bounds=${log_costmap_out_of_bounds}
log_rviz_crash=${log_rviz_crash}
spawn_pose_outside_costmap=${spawn_pose_outside_costmap}
snapshot_scan_topic=${scan_topic}
snapshot_odom_topic=${odom_topic}
snapshot_map_topic=${map_topic}
snapshot_tf_odom_base_footprint=${tf_odom_base_footprint}
snapshot_tf_map_base=${tf_map_base}
detected_root=${detected_root}
current_smallest_blocker=${current_smallest_blocker}
recommended_next_fix=${recommended_next_fix}
EOF

cat >"${REPORT}" <<EOF
# V3-0 Analyzer Log Evidence Fix

Generated: $(date -Is)

run_dir=${RUN_DIR}
log_spawn_success=${log_spawn_success}
log_odom_advertised=${log_odom_advertised}
log_odom_tf_published=${log_odom_tf_published}
log_robot_state_publisher_segments=${log_robot_state_publisher_segments}
log_nav2_managed_nodes_active=${log_nav2_managed_nodes_active}
log_costmap_out_of_bounds=${log_costmap_out_of_bounds}
log_rviz_crash=${log_rviz_crash}
spawn_pose_outside_costmap=${spawn_pose_outside_costmap}
detected_root=${detected_root}
current_smallest_blocker=${current_smallest_blocker}
recommended_next_fix=${recommended_next_fix}

The v3 analyzer uses log evidence from official launch logs, ROS logs, and snapshots. If spawn success and odom TF publication are present in logs, it does not classify the run as a complete spawn/odom absence unless both logs and snapshots prove that the topics disappeared permanently.
EOF

cat "${SUMMARY}"
