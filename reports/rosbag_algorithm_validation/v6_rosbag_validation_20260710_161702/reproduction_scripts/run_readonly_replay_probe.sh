#!/usr/bin/env bash
set -euo pipefail

ROOT=/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping
REPORT_DIR=/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping/reports/rosbag_algorithm_validation/v6_rosbag_validation_20260710_161702
BAG="$ROOT/rosbag2_2026_06_26-11_03_11"
LOG_DIR="$REPORT_DIR/logs"
EVIDENCE_DIR="$REPORT_DIR/evidence"

set +u
source /opt/ros/humble/setup.bash
source "$REPORT_DIR/colcon_install/setup.bash"
set -u
export ROS_DOMAIN_ID=186
export RMW_IMPLEMENTATION=rmw_fastrtps_cpp
export ROS_LOCALHOST_ONLY=1
export ROS_LOG_DIR="$LOG_DIR/ros_logs"
mkdir -p "$ROS_LOG_DIR"

pids=()
cleanup() {
  for pid in "${pids[@]:-}"; do
    if kill -0 "$pid" 2>/dev/null; then
      kill "$pid" 2>/dev/null || true
      wait "$pid" 2>/dev/null || true
    fi
  done
}
trap cleanup EXIT

{
  echo "ROOT=$ROOT"
  echo "BAG=$BAG"
  echo "ROS_DOMAIN_ID=$ROS_DOMAIN_ID"
  echo "RMW_IMPLEMENTATION=$RMW_IMPLEMENTATION"
  echo "ROS_LOCALHOST_ONLY=$ROS_LOCALHOST_ONLY"
  echo "full_bag_play_probe_cmd=timeout 8 ros2 bag play $BAG --clock --rate 1.0"
} > "$EVIDENCE_DIR/runtime_probe_commands.env"

set +e
timeout 8 ros2 bag play "$BAG" --clock --rate 1.0 > "$LOG_DIR/full_bag_play_probe.log" 2>&1
echo "full_bag_play_probe_exit=$?" >> "$EVIDENCE_DIR/runtime_probe_commands.env"
set -e

ros2 launch merge_mapping_bringup ground_mapping_bridge_readonly.launch.py \
  start_fast_livo:=false start_nav2:=false start_explore:=false start_rviz:=false \
  readonly_probe:=true publish_cmd_vel:=false use_sim_time:=true \
  > "$LOG_DIR/readonly_adapter_launch.log" 2>&1 &
pids+=("$!")
echo "readonly_adapter_launch_pid=${pids[-1]}" >> "$EVIDENCE_DIR/runtime_probe_commands.env"

sleep 5
ros2 node list > "$EVIDENCE_DIR/runtime_probe_nodes_before_play.txt" 2>&1 || true
ros2 topic list -t > "$EVIDENCE_DIR/runtime_probe_topics_before_play.txt" 2>&1 || true

ros2 bag play "$BAG" --clock --rate 1.0 \
  --topics /localization/pose /livox/imu /usb_cam/left/image_raw \
    /mavros/global_position/raw/fix /mavros/global_position/raw/gps_vel \
    /mavros/global_position/raw/satellites \
  > "$LOG_DIR/known_topic_bag_play.log" 2>&1 &
pids+=("$!")
echo "known_topic_bag_play_pid=${pids[-1]}" >> "$EVIDENCE_DIR/runtime_probe_commands.env"

sleep 20
ros2 topic list -t > "$EVIDENCE_DIR/runtime_probe_topics_during_play.txt" 2>&1 || true
ros2 node info /map3d_adapter_node > "$EVIDENCE_DIR/runtime_probe_map3d_adapter_node_info.txt" 2>&1 || true
ros2 node info /ground_tf_bridge_node > "$EVIDENCE_DIR/runtime_probe_ground_tf_bridge_node_info.txt" 2>&1 || true
ros2 node info /ground_3d_projection_node > "$EVIDENCE_DIR/runtime_probe_ground_projection_node_info.txt" 2>&1 || true

for topic in /bimodal/map_3d/pointcloud /bimodal/map_3d/local_registered /bimodal/localization/pose /ground/odom /odom /map /ground/map_2d /tf /tf_static /cmd_vel /cmd_vel_nav /cmd_vel_smoothed; do
  timeout 3 ros2 topic echo --once "$topic" > "$EVIDENCE_DIR/echo_${topic//\//_}.txt" 2>&1 || true
done

ros2 topic hz /bimodal/map_3d/pointcloud --window 3 > "$EVIDENCE_DIR/hz_bimodal_map_3d_pointcloud.txt" 2>&1 &
hz_pid=$!
sleep 5
kill "$hz_pid" 2>/dev/null || true
wait "$hz_pid" 2>/dev/null || true

ros2 topic list -t > "$EVIDENCE_DIR/runtime_probe_topics_after_sampling.txt" 2>&1 || true
