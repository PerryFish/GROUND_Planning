#!/usr/bin/env bash
set -euo pipefail
ROOT=/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping
SOURCE_BAG="$ROOT/rosbag2_2026_06_26-11_03_11"
REPORT_DIR="/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping/reports/p10_fast_livo_full_shadow/v6_p10_20260710_212013"
CONFIG="/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping/reports/p10_fast_livo_full_shadow/v6_p10_20260710_212013/validation_config/04_selected_mid360_lio_only.yaml"
DERIVED_BAG="/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping/derived_rosbags/rosbag2_v6_fast_livo_p10_v6_p10_20260710_212013"
LOG_DIR="$REPORT_DIR/logs"
EVIDENCE_DIR="$REPORT_DIR/evidence"
mkdir -p "$LOG_DIR/ros_logs" "$EVIDENCE_DIR" "$(dirname "$DERIVED_BAG")"
set +u
source /opt/ros/humble/setup.bash
source "$ROOT/fast_livo_reprocess_ws/install/setup.bash"
set -u
export ROS_DOMAIN_ID=186
export RMW_IMPLEMENTATION=rmw_fastrtps_cpp
export ROS_LOCALHOST_ONLY=1
export ROS_LOG_DIR="$LOG_DIR/ros_logs"
export RCUTILS_LOGGING_BUFFERED_STREAM=1
PIDS=()
cleanup() {
  for pid in "${PIDS[@]:-}"; do
    if kill -0 "$pid" 2>/dev/null; then kill "$pid" 2>/dev/null || true; fi
  done
  sleep 3
  for pid in "${PIDS[@]:-}"; do
    if kill -0 "$pid" 2>/dev/null; then kill -9 "$pid" 2>/dev/null || true; fi
  done
}
trap cleanup EXIT
{
  date
  echo "ROS_DOMAIN_ID=$ROS_DOMAIN_ID"
  echo "CONFIG=$CONFIG"
  echo "DERIVED_BAG=$DERIVED_BAG"
  echo "rate=1.0"
} > "$EVIDENCE_DIR/06_full_replay_command.env"
ros2 run fast_livo fastlivo_mapping --ros-args --params-file "$CONFIG" > "$LOG_DIR/06_fast_livo_full_node.log" 2>&1 &
PIDS+=("$!")
echo "fast_livo_pid=${PIDS[-1]}" > "$EVIDENCE_DIR/06_full_replay_pids.env"
sleep 8
ros2 bag record -o "$DERIVED_BAG" /aft_mapped_to_init /cloud_registered /Laser_map /tf /tf_static /path /map_status > "$LOG_DIR/06_full_record.log" 2>&1 &
PIDS+=("$!")
echo "record_pid=${PIDS[-1]}" >> "$EVIDENCE_DIR/06_full_replay_pids.env"
sleep 4
ros2 bag play "$SOURCE_BAG" --clock --rate 1.0 --topics /livox/lidar /livox/imu > "$LOG_DIR/06_full_bag_play.log" 2>&1 &
PIDS+=("$!")
echo "bag_play_pid=${PIDS[-1]}" >> "$EVIDENCE_DIR/06_full_replay_pids.env"
wait "${PIDS[-1]}" || true
sleep 10
cleanup
trap - EXIT
wait || true
