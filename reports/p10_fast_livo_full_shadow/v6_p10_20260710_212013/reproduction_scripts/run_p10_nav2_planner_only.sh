#!/usr/bin/env bash
set -euo pipefail
ROOT=/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping
REPORT_DIR="/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping/reports/p10_fast_livo_full_shadow/v6_p10_20260710_212013"
PARAMS="$REPORT_DIR/validation_config/09_nav2_planner_params.yaml"
LOG_DIR="$REPORT_DIR/logs"; EVIDENCE_DIR="$REPORT_DIR/evidence"; mkdir -p "$LOG_DIR/ros_logs" "$EVIDENCE_DIR"
set +u
source /opt/ros/humble/setup.bash
source "$ROOT/merge_mapping_ws/install/setup.bash"
set -u
export ROS_DOMAIN_ID=188
export RMW_IMPLEMENTATION=rmw_fastrtps_cpp
export ROS_LOCALHOST_ONLY=1
export ROS_LOG_DIR="$LOG_DIR/ros_logs"
PIDS=()
cleanup(){ for pid in "${PIDS[@]:-}"; do kill "$pid" 2>/dev/null || true; done; sleep 2; for pid in "${PIDS[@]:-}"; do kill -9 "$pid" 2>/dev/null || true; done; }
trap cleanup EXIT
ros2 run tf2_ros static_transform_publisher 0 0 0 0 0 0 map base_link > "$LOG_DIR/09_static_tf.log" 2>&1 & PIDS+=("$!")
ros2 run nav2_map_server map_server --ros-args --params-file "$PARAMS" > "$LOG_DIR/09_map_server.log" 2>&1 & PIDS+=("$!")
ros2 run nav2_planner planner_server --ros-args --params-file "$PARAMS" > "$LOG_DIR/09_planner_server.log" 2>&1 & PIDS+=("$!")
ros2 run nav2_lifecycle_manager lifecycle_manager --ros-args -r __node:=lifecycle_manager_planner --params-file "$PARAMS" > "$LOG_DIR/09_lifecycle.log" 2>&1 & PIDS+=("$!")
echo "pids=${PIDS[*]}" > "$EVIDENCE_DIR/09_nav2_pids.env"
sleep 12
python3 "$REPORT_DIR/reproduction_scripts/p10_nav2_multi_goal_client.py" "$EVIDENCE_DIR/09_goal_candidates.csv" "$EVIDENCE_DIR/09_planner_results.csv" > "$LOG_DIR/09_nav2_client.log" 2>&1 || true
cleanup
trap - EXIT
wait || true
