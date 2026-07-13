#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LATEST="${ROOT}/test-log/latest"
RUN_DIR="${1:-${GROUND_EXPLORE_RUN_DIR:-${LATEST}}}"
if [ -L "${RUN_DIR}" ]; then RUN_DIR="$(readlink -f "${RUN_DIR}")"; fi
SUMMARY="${RUN_DIR}/official_center_spawn_v4_analysis.md"
REPORT="${ROOT}/reports/V5_0_spawn_success_analyzer_fix.md"
mkdir -p "${RUN_DIR}" "${ROOT}/reports"

has_log() { rg -qi -- "$1" "${RUN_DIR}/logs" "${RUN_DIR}/ros-log" 2>/dev/null; }
value_from_snap() {
  local key="$1"
  grep -h "^${key}=" "${RUN_DIR}/snapshots"/snapshot_*.md "${RUN_DIR}/host_ros_graph_snapshot_final.md" 2>/dev/null | tail -1 | cut -d= -f2-
}
topic_has_data() {
  local topic="$1"
  timeout 5 ros2 topic echo "${topic}" --once >/dev/null 2>&1
}
topic_has_pub() {
  local topic="$1"
  timeout 5 ros2 topic info "${topic}" -v 2>/dev/null | grep -Eq "Publisher count: [1-9]|Publishers: [1-9]"
}
topic_has_sub() {
  local topic="$1"
  timeout 5 ros2 topic info "${topic}" -v 2>/dev/null | grep -Eq "Subscription count: [1-9]|Subscribers: [1-9]"
}
gazebo_model_found_runtime=FAIL
if timeout 8 ros2 service call /get_entity_state gazebo_msgs/srv/GetEntityState "{name: 'turtlebot3_waffle', reference_frame: 'world'}" 2>/dev/null | grep -qi "success=True\\|success: true"; then
  gazebo_model_found_runtime=PASS
elif timeout 8 ros2 service call /gazebo/get_entity_state gazebo_msgs/srv/GetEntityState "{name: 'turtlebot3_waffle', reference_frame: 'world'}" 2>/dev/null | grep -qi "success=True\\|success: true"; then
  gazebo_model_found_runtime=PASS
elif timeout 6 ros2 topic echo /model_states --once 2>/dev/null | grep -q "turtlebot3_waffle"; then
  gazebo_model_found_runtime=PASS
fi

log_spawn_success="$(has_log 'SpawnEntity: Successfully spawned entity \[turtlebot3_waffle\]' && echo YES || echo NO)"
log_odom_advertised="$(has_log 'Advertise odometry on \[/odom\]' && echo YES || echo NO)"
log_odom_tf_published="$(has_log 'Publishing odom transforms between \[odom\] and \[base_footprint\]' && echo YES || echo NO)"
scan_topic="$(value_from_snap scan_topic)"; [ -n "${scan_topic}" ] || scan_topic=FAIL
odom_topic="$(value_from_snap odom_topic)"; [ -n "${odom_topic}" ] || odom_topic=FAIL
joint_states_topic="$(value_from_snap joint_states_topic)"; [ -n "${joint_states_topic}" ] || joint_states_topic=FAIL
cmd_vel_subscriber="$(value_from_snap cmd_vel_subscriber)"; [ -n "${cmd_vel_subscriber}" ] || cmd_vel_subscriber=FAIL

scan_runtime=FAIL
odom_runtime=FAIL
joint_states_runtime=FAIL
cmd_vel_runtime=FAIL
if [ "${scan_topic}" = "PASS" ] || { topic_has_pub /scan && topic_has_data /scan; }; then scan_runtime=PASS; fi
if [ "${odom_topic}" = "PASS" ] || { topic_has_pub /odom && topic_has_data /odom; }; then odom_runtime=PASS; fi
if [ "${joint_states_topic}" = "PASS" ] || topic_has_data /joint_states; then joint_states_runtime=PASS; fi
if [ "${cmd_vel_subscriber}" = "PASS" ] || topic_has_sub /cmd_vel; then cmd_vel_runtime=PASS; fi
plugin_node_runtime="$(timeout 5 ros2 node list 2>/dev/null | grep -Eiq 'turtlebot3_diff_drive|gazebo' && echo PASS || echo FAIL)"

evidence_count=0
[ "${log_spawn_success}" = "YES" ] && evidence_count=$((evidence_count + 1))
[ "${gazebo_model_found_runtime}" = "PASS" ] && evidence_count=$((evidence_count + 1))
[ "${scan_runtime}" = "PASS" ] && evidence_count=$((evidence_count + 1))
[ "${odom_runtime}" = "PASS" ] && evidence_count=$((evidence_count + 1))
[ "${joint_states_runtime}" = "PASS" ] && evidence_count=$((evidence_count + 1))
[ "${plugin_node_runtime}" = "PASS" ] && evidence_count=$((evidence_count + 1))
[ "${cmd_vel_runtime}" = "PASS" ] && evidence_count=$((evidence_count + 1))

spawn_success=FAIL
[ "${evidence_count}" -ge 2 ] && spawn_success=PASS
spawn_log_missing_but_runtime_topics_present=NO
if [ "${log_spawn_success}" = "NO" ] && [ "${scan_runtime}" = "PASS" ] && [ "${odom_runtime}" = "PASS" ]; then
  spawn_log_missing_but_runtime_topics_present=YES
fi

costmap_out_of_bounds="$(has_log 'Robot is out of bounds of the costmap|Sensor origin .*out of map bounds' && echo YES || echo NO)"
rviz_crash="$(has_log 'rviz2 process has died.*exit code -11|rviz2.*exit code -11|segmentation fault' && echo YES || echo NO)"
detected_root=UNKNOWN
if [ "${costmap_out_of_bounds}" = "YES" ]; then
  detected_root=SPAWN_POSE_OR_COSTMAP_BOUNDS_ERROR
elif [ "${spawn_success}" = "FAIL" ]; then
  detected_root=SPAWN_RUNTIME_NOT_CONFIRMED
elif [ "${log_odom_tf_published}" = "NO" ] && [ "$(value_from_snap tf_odom_base_footprint)" != "PASS" ]; then
  detected_root=ODOM_TF_NOT_PUBLISHED
elif [ "${rviz_crash}" = "YES" ]; then
  detected_root=RVIZ_CRASH
fi

cat >"${SUMMARY}" <<EOF
# Official Center Spawn V4 Analysis

Generated: $(date -Is)
run_dir=${RUN_DIR}

spawn_success=${spawn_success}
spawn_evidence_count=${evidence_count}
log_spawn_success=${log_spawn_success}
gazebo_model_found_runtime=${gazebo_model_found_runtime}
scan_runtime=${scan_runtime}
odom_runtime=${odom_runtime}
joint_states_runtime=${joint_states_runtime}
plugin_node_runtime=${plugin_node_runtime}
cmd_vel_runtime=${cmd_vel_runtime}
spawn_log_missing_but_runtime_topics_present=${spawn_log_missing_but_runtime_topics_present}
log_odom_advertised=${log_odom_advertised}
log_odom_tf_published=${log_odom_tf_published}
costmap_out_of_bounds=${costmap_out_of_bounds}
rviz_crash=${rviz_crash}
detected_root=${detected_root}
EOF

cat >"${REPORT}" <<EOF
# V5-0 Spawn Success Analyzer Fix

Generated: $(date -Is)

run_dir=${RUN_DIR}
spawn_success=${spawn_success}
spawn_evidence_count=${evidence_count}
log_spawn_success=${log_spawn_success}
gazebo_model_found_runtime=${gazebo_model_found_runtime}
scan_runtime=${scan_runtime}
odom_runtime=${odom_runtime}
joint_states_runtime=${joint_states_runtime}
plugin_node_runtime=${plugin_node_runtime}
cmd_vel_runtime=${cmd_vel_runtime}
spawn_log_missing_but_runtime_topics_present=${spawn_log_missing_but_runtime_topics_present}

The analyzer now requires at least two independent spawn/runtime evidence classes and no longer reports complete spawn failure when scan and odom are both present.
EOF

cat "${SUMMARY}"
