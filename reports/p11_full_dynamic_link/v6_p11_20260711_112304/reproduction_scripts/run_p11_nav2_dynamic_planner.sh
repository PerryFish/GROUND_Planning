#!/usr/bin/env bash
set -euo pipefail
ROOT=/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping
REPORT_DIR=/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping/reports/p11_full_dynamic_link/v6_p11_20260711_112304
BAG=/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping/derived_rosbags/rosbag2_v6_p11_adapter_full_0p5_20260711_112304
PARAMS="$REPORT_DIR/validation_config/p11_nav2_safe_planner_params.yaml"
LOG_DIR="$REPORT_DIR/logs"
EVIDENCE_DIR="$REPORT_DIR/evidence"
mkdir -p "$LOG_DIR/ros_nav2_dynamic" "$EVIDENCE_DIR/nav2_paths"

set +u
source /opt/ros/humble/setup.bash
source "$ROOT/merge_mapping_ws/install/setup.bash"
set -u

export ROS_DOMAIN_ID=192
export RMW_IMPLEMENTATION=rmw_fastrtps_cpp
export ROS_LOCALHOST_ONLY=1
export ROS_LOG_DIR="$LOG_DIR/ros_nav2_dynamic"

PIDS=()
cleanup() {
  for pid in "${PIDS[@]:-}"; do kill -INT "$pid" 2>/dev/null || true; done
  sleep 4
  for pid in "${PIDS[@]:-}"; do kill "$pid" 2>/dev/null || true; done
}
trap cleanup EXIT

ros2 run nav2_planner planner_server --ros-args --params-file "$PARAMS" > "$LOG_DIR/05_planner_server.log" 2>&1 &
PIDS+=("$!")
ros2 run nav2_lifecycle_manager lifecycle_manager --ros-args -r __node:=lifecycle_manager_planner --params-file "$PARAMS" > "$LOG_DIR/05_lifecycle.log" 2>&1 &
PIDS+=("$!")
sleep 6
ros2 bag play "$BAG" --clock --rate 20.0 --topics /map /tf /tf_static > "$LOG_DIR/05_nav2_bag_play.log" 2>&1 &
PIDS+=("$!")
sleep 25
ros2 param dump /planner_server > "$EVIDENCE_DIR/05_costmap_parameter_dump.yaml" 2> "$LOG_DIR/05_param_dump.err" || true
python3 "$REPORT_DIR/reproduction_scripts/p11_nav2_dynamic_multi_goal_client.py" \
  "$EVIDENCE_DIR/05_goal_candidates.csv" "$EVIDENCE_DIR" > "$LOG_DIR/05_nav2_dynamic_client.log" 2>&1 || true

cleanup
trap - EXIT
wait || true
