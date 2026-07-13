#!/usr/bin/env bash
set -euo pipefail
ROOT=/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping
REPORT_DIR="/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping/reports/p10_fast_livo_full_shadow/v6_p10_20260710_212013"
DERIVED_BAG="/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping/derived_rosbags/rosbag2_v6_fast_livo_p10_v6_p10_20260710_212013"
ADAPTER_BAG="/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping/derived_rosbags/rosbag2_v6_p10_adapter_outputs_v6_p10_20260710_212013"
LOG_DIR="$REPORT_DIR/logs"
EVIDENCE_DIR="$REPORT_DIR/evidence"
mkdir -p "$LOG_DIR/ros_logs" "$EVIDENCE_DIR" "$(dirname "$ADAPTER_BAG")"
set +u
source /opt/ros/humble/setup.bash
source "$ROOT/merge_mapping_ws/install/setup.bash"
source "$ROOT/fast_livo_reprocess_ws/install/setup.bash"
set -u
export ROS_DOMAIN_ID=187
export RMW_IMPLEMENTATION=rmw_fastrtps_cpp
export ROS_LOCALHOST_ONLY=1
export ROS_LOG_DIR="$LOG_DIR/ros_logs"
PIDS=()
cleanup(){ for pid in "${PIDS[@]:-}"; do kill "$pid" 2>/dev/null || true; done; sleep 2; for pid in "${PIDS[@]:-}"; do kill -9 "$pid" 2>/dev/null || true; done; }
trap cleanup EXIT
ros2 launch merge_mapping_bringup ground_mapping_bridge_readonly.launch.py publish_cmd_vel:=false > "$LOG_DIR/07_adapter_launch.log" 2>&1 &
PIDS+=("$!"); echo "adapter_launch_pid=${PIDS[-1]}" > "$EVIDENCE_DIR/07_adapter_pids.env"
sleep 8
ros2 bag record -o "$ADAPTER_BAG" /bimodal/map_3d/local_registered /bimodal/map_3d/pointcloud /bimodal/map_3d/status /bimodal/localization/pose /ground/odom /odom /map /ground/map_2d /tf /tf_static > "$LOG_DIR/07_adapter_record.log" 2>&1 &
PIDS+=("$!"); echo "record_pid=${PIDS[-1]}" >> "$EVIDENCE_DIR/07_adapter_pids.env"
sleep 3
ros2 bag play "$DERIVED_BAG" --clock --rate 2.0 --topics /aft_mapped_to_init /cloud_registered /Laser_map /path /map_status /tf > "$LOG_DIR/07_adapter_bag_play.log" 2>&1 &
PIDS+=("$!"); echo "bag_play_pid=${PIDS[-1]}" >> "$EVIDENCE_DIR/07_adapter_pids.env"
sleep 90
cleanup
trap - EXIT
wait || true
