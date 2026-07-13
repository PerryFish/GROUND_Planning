#!/usr/bin/env bash
set -euo pipefail

ROOT=/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping
REPORT_DIR=/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping/reports/p10_fast_livo_full_shadow/v6_p10_20260710_212013
LOG_DIR="$REPORT_DIR/logs"
EVIDENCE_DIR="$REPORT_DIR/evidence"
CONFIG_DIR="$REPORT_DIR/validation_config"
SCRIPT_DIR="$REPORT_DIR/reproduction_scripts"
EXPLORE_WS="$ROOT/p10_explore_ws"
MAP_YAML="$EVIDENCE_DIR/08_projection_map.yaml"
POSE_FILE="$EVIDENCE_DIR/10_explore_initial_pose.txt"

export ROS_DOMAIN_ID=186
export RMW_IMPLEMENTATION=rmw_fastrtps_cpp
export ROS_LOCALHOST_ONLY=1
export ROS_LOG_DIR="$LOG_DIR/ros"
mkdir -p "$ROS_LOG_DIR"

set +u
source /opt/ros/humble/setup.bash
source "$EXPLORE_WS/install/setup.bash"
set -u

cat > "$CONFIG_DIR/10_explore_lite_shadow_params.yaml" <<'YAML'
explore_node:
  ros__parameters:
    use_sim_time: false
    robot_base_frame: base_link
    return_to_init: false
    costmap_topic: /map
    costmap_updates_topic: /map_updates
    visualize: true
    planner_frequency: 1.0
    progress_timeout: 2.0
    potential_scale: 1.0
    orientation_scale: 0.0
    gain_scale: 1.0
    transform_tolerance: 1.0
    min_frontier_size: 0.2
YAML

read_kv() { awk -F= -v k="$1" '$1==k{print $2}' "$POSE_FILE"; }
X=$(read_kv x); Y=$(read_kv y); Z=$(read_kv z)
QX=$(read_kv qx); QY=$(read_kv qy); QZ=$(read_kv qz); QW=$(read_kv qw)

PIDS=()
cleanup() {
  for pid in "${PIDS[@]:-}"; do
    if kill -0 "$pid" 2>/dev/null; then
      kill "$pid" 2>/dev/null || true
      wait "$pid" 2>/dev/null || true
    fi
  done
}
trap cleanup EXIT

python3 "$SCRIPT_DIR/p10_explore_shadow_action_server.py" \
  --output-dir "$EVIDENCE_DIR" --abort-delay 0.25 \
  > "$LOG_DIR/10_shadow_action_server.log" 2>&1 &
PIDS+=("$!")

python3 "$SCRIPT_DIR/publish_projection_map.py" \
  --map-yaml "$MAP_YAML" --topic /map --frame-id map \
  > "$LOG_DIR/10_projection_map_publisher.log" 2>&1 &
PIDS+=("$!")

ros2 run tf2_ros static_transform_publisher \
  "$X" "$Y" "$Z" "$QX" "$QY" "$QZ" "$QW" map base_link \
  > "$LOG_DIR/10_static_tf.log" 2>&1 &
PIDS+=("$!")

sleep 3

ros2 run explore_lite explore \
  --ros-args --params-file "$CONFIG_DIR/10_explore_lite_shadow_params.yaml" \
  > "$LOG_DIR/10_explore_runtime.log" 2>&1 &
PIDS+=("$!")

printf 'action_server_pid=%s\nmap_publisher_pid=%s\nstatic_tf_pid=%s\nexplore_pid=%s\n' \
  "${PIDS[0]}" "${PIDS[1]}" "${PIDS[2]}" "${PIDS[3]}" > "$EVIDENCE_DIR/10_explore_shadow_pids.env"

sleep 120

ros2 topic list > "$EVIDENCE_DIR/10_ros_topic_list_after_explore.txt" 2>&1 || true
exit 0
