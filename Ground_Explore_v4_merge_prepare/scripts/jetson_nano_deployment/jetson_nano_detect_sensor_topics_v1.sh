#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
REPORT_DIR="${ROOT}/reports/jetson_nano_deployment"
OUT="${REPORT_DIR}/JETSON_NANO_SENSOR_TOPIC_DETECTION_V1.md"
RUN_DIR="${JETSON_NANO_RUN_DIR:-}"
TOPICS_TYPES="$(mktemp)"
trap 'rm -f "${TOPICS_TYPES}"' EXIT
mkdir -p "${REPORT_DIR}" "${RUN_DIR:-${REPORT_DIR}}"

timeout 10s ros2 topic list -t >"${TOPICS_TYPES}" 2>/dev/null || true

find_topic_by_type() {
  local type="$1"
  local preferred_regex="$2"
  awk -v type="${type}" 'index($0, "[" type "]") {print $1}' "${TOPICS_TYPES}" | grep -E "${preferred_regex}" | head -1
}

find_any_topic_by_type() {
  local type="$1"
  awk -v type="${type}" 'index($0, "[" type "]") {print $1}' "${TOPICS_TYPES}" | head -1
}

extract_field_once() {
  local topic="$1"
  local regex="$2"
  [ -n "${topic}" ] || return 0
  timeout 5s ros2 topic echo "${topic}" --once 2>/dev/null | awk -F ': ' -v re="${regex}" '$0 ~ re {print $2; exit}' | tr -d '"'
}

measure_hz() {
  local topic="$1"
  [ -n "${topic}" ] || return 0
  timeout 8s ros2 topic hz "${topic}" 2>/dev/null | awk '/average rate:/ {print $3; exit}'
}

scan_topic="$(find_topic_by_type sensor_msgs/msg/LaserScan '^/(scan|scan_raw|base_scan|laser_scan|lidar_scan)$' || true)"
[ -n "${scan_topic}" ] || scan_topic="$(find_any_topic_by_type sensor_msgs/msg/LaserScan || true)"
odom_topic="$(find_topic_by_type nav_msgs/msg/Odometry '^/(odom|odom_raw|wheel/odom|odometry)$' || true)"
[ -n "${odom_topic}" ] || odom_topic="$(find_any_topic_by_type nav_msgs/msg/Odometry || true)"
imu_topic="$(find_topic_by_type sensor_msgs/msg/Imu '^/(imu|imu/data|imu/data_raw)$' || true)"
[ -n "${imu_topic}" ] || imu_topic="$(find_any_topic_by_type sensor_msgs/msg/Imu || true)"
stereo_left_topic="$(awk '$0 ~ /sensor_msgs\\/msg\\/Image/ {print $1}' "${TOPICS_TYPES}" | grep -E 'left|/image_raw' | head -1 || true)"
stereo_right_topic="$(awk '$0 ~ /sensor_msgs\\/msg\\/Image/ {print $1}' "${TOPICS_TYPES}" | grep -E 'right|/image_raw' | tail -1 || true)"
pointcloud_topic="$(find_any_topic_by_type sensor_msgs/msg/PointCloud2 || true)"
cmd_vel_topic="$(awk '$0 ~ /geometry_msgs\\/msg\\/Twist/ {print $1}' "${TOPICS_TYPES}" | grep -E '^/(cmd_vel|cmd_vel_nav|cmd_vel_safe)$' | head -1 || true)"

scan_detected=NO
odom_detected=NO
imu_detected=NO
stereo_left_detected=NO
stereo_right_detected=NO
pointcloud_detected=NO
cmd_vel_detected=NO
[ -n "${scan_topic}" ] && scan_detected=YES
[ -n "${odom_topic}" ] && odom_detected=YES
[ -n "${imu_topic}" ] && imu_detected=YES
[ -n "${stereo_left_topic}" ] && stereo_left_detected=YES
[ -n "${stereo_right_topic}" ] && stereo_right_detected=YES
[ -n "${pointcloud_topic}" ] && pointcloud_detected=YES
[ -n "${cmd_vel_topic}" ] && cmd_vel_detected=YES

scan_hz="$(measure_hz "${scan_topic}")"
odom_hz="$(measure_hz "${odom_topic}")"
scan_frame_id="$(extract_field_once "${scan_topic}" 'frame_id:')"
odom_frame_id="$(extract_field_once "${odom_topic}" 'frame_id:')"
odom_child_frame_id="$(extract_field_once "${odom_topic}" 'child_frame_id:')"

result=NOT_RUNNING
[ -s "${TOPICS_TYPES}" ] && result=PARTIAL
[ "${scan_detected}" = "YES" ] && [ "${odom_detected}" = "YES" ] && result=PASS

{
  echo "# Jetson Nano Sensor Topic Detection V1"
  echo
  echo "generated_at=$(date -Is)"
  echo
  echo "JETSON_NANO_SENSOR_TOPIC_DETECTION_V1"
  echo "scan_topic_detected=${scan_detected}"
  echo "scan_topic=${scan_topic:-CHANGE_ME}"
  echo "scan_type=sensor_msgs/msg/LaserScan"
  echo "scan_hz=${scan_hz:-UNKNOWN}"
  echo "scan_frame_id=${scan_frame_id:-UNKNOWN}"
  echo "odom_topic_detected=${odom_detected}"
  echo "odom_topic=${odom_topic:-CHANGE_ME}"
  echo "odom_type=nav_msgs/msg/Odometry"
  echo "odom_hz=${odom_hz:-UNKNOWN}"
  echo "odom_frame_id=${odom_frame_id:-UNKNOWN}"
  echo "odom_child_frame_id=${odom_child_frame_id:-UNKNOWN}"
  echo "imu_topic_detected=${imu_detected}"
  echo "imu_topic=${imu_topic:-CHANGE_ME}"
  echo "stereo_left_detected=${stereo_left_detected}"
  echo "stereo_right_detected=${stereo_right_detected}"
  echo "pointcloud_detected=${pointcloud_detected}"
  echo "cmd_vel_topic_detected=${cmd_vel_detected}"
  echo "cmd_vel_topic=${cmd_vel_topic:-CHANGE_ME}"
  echo "sensor_topic_detection_result=${result}"
  echo
  echo "## Topic List With Types"
  echo
  echo '```text'
  cat "${TOPICS_TYPES}"
  echo '```'
  echo
  echo "## Safety"
  echo
  echo "This script only reads topics. It does not publish /cmd_vel, /cmd_vel_nav, or /cmd_vel_safe."
} >"${OUT}"

[ -n "${RUN_DIR}" ] && cp -a "${OUT}" "${RUN_DIR}/" 2>/dev/null || true
echo "report=${OUT}"
