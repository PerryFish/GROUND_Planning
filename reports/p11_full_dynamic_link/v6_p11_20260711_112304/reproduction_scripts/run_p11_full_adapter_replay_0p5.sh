#!/usr/bin/env bash
set -euo pipefail

ROOT=/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping
REPORT_DIR=/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping/reports/p11_full_dynamic_link/v6_p11_20260711_112304
LOG_DIR="$REPORT_DIR/logs"
EVIDENCE_DIR="$REPORT_DIR/evidence"
SCRIPT_DIR="$REPORT_DIR/reproduction_scripts"
DERIVED_BAG="$ROOT/derived_rosbags/rosbag2_v6_fast_livo_p10_v6_p10_20260710_212013"
P11_ADAPTER_BAG="$ROOT/derived_rosbags/rosbag2_v6_p11_adapter_full_0p5_20260711_112304"
FINAL_PCD="$EVIDENCE_DIR/01_final_laser_map_0p5.pcd"

mkdir -p "$LOG_DIR/ros_adapter" "$EVIDENCE_DIR" "$ROOT/derived_rosbags"
if [ -e "$P11_ADAPTER_BAG" ]; then
  QUARANTINE="$REPORT_DIR/_cleanup_quarantine_20260711_112304"
  mkdir -p "$QUARANTINE"
  mv "$P11_ADAPTER_BAG" "$QUARANTINE/"
fi

set +u
source /opt/ros/humble/setup.bash
source "$ROOT/merge_mapping_ws/install/setup.bash"
source "$ROOT/fast_livo_reprocess_ws/install/setup.bash"
set -u

export ROS_DOMAIN_ID=191
export RMW_IMPLEMENTATION=rmw_fastrtps_cpp
export ROS_LOCALHOST_ONLY=1
export ROS_LOG_DIR="$LOG_DIR/ros_adapter"

PIDS=()
cleanup() {
  for pid in "${PIDS[@]:-}"; do
    if kill -0 "$pid" 2>/dev/null; then
      kill -INT "$pid" 2>/dev/null || true
    fi
  done
  sleep 5
  for pid in "${PIDS[@]:-}"; do
    if kill -0 "$pid" 2>/dev/null; then
      kill "$pid" 2>/dev/null || true
    fi
  done
}
trap cleanup EXIT

python3 "$SCRIPT_DIR/p11_registered_cloud_accumulator.py" \
  --metrics-csv "$EVIDENCE_DIR/01_laser_map_metrics_0p5.csv" \
  --final-pcd "$FINAL_PCD" \
  --voxel-size 0.15 \
  --max-range 120.0 \
  --publish-rate 1.0 \
  --publish-max-points 120000 \
  > "$LOG_DIR/01_accumulator.log" 2>&1 &
PIDS+=("$!")
ACC_PID="${PIDS[-1]}"

ros2 launch merge_mapping_bringup ground_mapping_bridge_readonly.launch.py publish_cmd_vel:=false \
  > "$LOG_DIR/02_adapter_launch.log" 2>&1 &
PIDS+=("$!")
ADAPTER_PID="${PIDS[-1]}"

sleep 10

ros2 bag record -o "$P11_ADAPTER_BAG" \
  /validation/fast_livo/laser_map \
  /validation/fast_livo/laser_map_increment \
  /validation/fast_livo/laser_map_status \
  /Laser_map \
  /bimodal/map_3d/local_registered \
  /bimodal/map_3d/pointcloud \
  /bimodal/map_3d/status \
  /bimodal/localization/pose \
  /ground/odom \
  /odom \
  /map \
  /ground/map_2d \
  /ground/projection_status \
  /tf \
  /tf_static \
  > "$LOG_DIR/02_adapter_record.log" 2>&1 &
PIDS+=("$!")
REC_PID="${PIDS[-1]}"

sleep 3

ros2 bag play "$DERIVED_BAG" \
  --clock \
  --rate 0.5 \
  --topics /aft_mapped_to_init /cloud_registered /path /tf /tf_static \
  > "$LOG_DIR/02_adapter_bag_play.log" 2>&1 &
BAG_PID="$!"
echo "accumulator_pid=$ACC_PID" > "$EVIDENCE_DIR/02_adapter_pids.env"
echo "adapter_pid=$ADAPTER_PID" >> "$EVIDENCE_DIR/02_adapter_pids.env"
echo "record_pid=$REC_PID" >> "$EVIDENCE_DIR/02_adapter_pids.env"
echo "bag_play_pid=$BAG_PID" >> "$EVIDENCE_DIR/02_adapter_pids.env"

set +e
wait "$BAG_PID"
BAG_STATUS=$?
set -e
echo "bag_play_exit_code=$BAG_STATUS" > "$EVIDENCE_DIR/02_node_exit_status.env"

sleep 10

kill -INT "$REC_PID" 2>/dev/null || true
wait "$REC_PID" 2>/dev/null || true
kill -INT "$ADAPTER_PID" 2>/dev/null || true
kill -INT "$ACC_PID" 2>/dev/null || true
wait "$ADAPTER_PID" 2>/dev/null || true
wait "$ACC_PID" 2>/dev/null || true
trap - EXIT

ros2 bag info "$P11_ADAPTER_BAG" > "$EVIDENCE_DIR/02_adapter_bag_info_0p5.txt" 2> "$LOG_DIR/02_adapter_bag_info.err"
find "$P11_ADAPTER_BAG" -type f -print0 | sort -z | xargs -0 sha256sum > "$EVIDENCE_DIR/02_adapter_bag_0p5.sha256"
printf '%s\n' "$P11_ADAPTER_BAG" > "$EVIDENCE_DIR/02_adapter_bag_path_0p5.txt"
echo "full Python deserialization analysis skipped for 0.5x replay; lightweight sqlite analysis is run by the driver after replay" > "$LOG_DIR/02_analyze_adapter_bag_0p5.log"
