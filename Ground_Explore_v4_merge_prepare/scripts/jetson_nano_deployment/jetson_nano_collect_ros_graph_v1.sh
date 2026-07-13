#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
REPORT_DIR="${ROOT}/reports/jetson_nano_deployment"
OUT="${REPORT_DIR}/JETSON_NANO_ROS_GRAPH_V1.md"
RUN_DIR="${JETSON_NANO_RUN_DIR:-}"
TOPICS_TMP="$(mktemp)"
trap 'rm -f "${TOPICS_TMP}"' EXIT
mkdir -p "${REPORT_DIR}" "${RUN_DIR:-${REPORT_DIR}}"

run_cmd() {
  local title="$1"
  shift
  {
    echo
    echo "## ${title}"
    echo
    echo '```text'
    timeout 8s "$@" 2>&1 || true
    echo '```'
  } >>"${OUT}"
}

ros_graph_visible=NO
timeout 8s ros2 topic list >"${TOPICS_TMP}" 2>/dev/null && [ -s "${TOPICS_TMP}" ] && ros_graph_visible=YES
scan_candidate_topics="$(grep -E '^/(scan|scan_raw|base_scan|laser_scan|lidar_scan)$' "${TOPICS_TMP}" 2>/dev/null | paste -sd, - || true)"
odom_candidate_topics="$(grep -E '^/(odom|odom_raw|wheel/odom|odometry)$' "${TOPICS_TMP}" 2>/dev/null | paste -sd, - || true)"
cmd_vel_candidate_topics="$(grep -E '^/(cmd_vel|cmd_vel_nav|cmd_vel_safe)$' "${TOPICS_TMP}" 2>/dev/null | paste -sd, - || true)"
imu_candidate_topics="$(grep -E '^/(imu|imu/data|imu/data_raw)$' "${TOPICS_TMP}" 2>/dev/null | paste -sd, - || true)"
stereo_candidate_topics="$(grep -E '^/(stereo|camera)' "${TOPICS_TMP}" 2>/dev/null | paste -sd, - || true)"
tf_visible=NO
tf_static_visible=NO
grep -qx '/tf' "${TOPICS_TMP}" 2>/dev/null && tf_visible=YES
grep -qx '/tf_static' "${TOPICS_TMP}" 2>/dev/null && tf_static_visible=YES
result=NOT_RUNNING
[ "${ros_graph_visible}" = "YES" ] && result=PASS

{
  echo "# Jetson Nano ROS Graph V1"
  echo
  echo "generated_at=$(date -Is)"
  echo
  echo "JETSON_NANO_ROS_GRAPH_V1"
  echo "ros_graph_visible=${ros_graph_visible}"
  echo "scan_candidate_topics=${scan_candidate_topics:-NONE}"
  echo "odom_candidate_topics=${odom_candidate_topics:-NONE}"
  echo "cmd_vel_candidate_topics=${cmd_vel_candidate_topics:-NONE}"
  echo "imu_candidate_topics=${imu_candidate_topics:-NONE}"
  echo "stereo_candidate_topics=${stereo_candidate_topics:-NONE}"
  echo "tf_visible=${tf_visible}"
  echo "tf_static_visible=${tf_static_visible}"
  echo "ros_graph_result=${result}"
  echo
  echo "## Safety"
  echo
  echo "This script only reads the ROS graph and does not publish topics."
} >"${OUT}"

run_cmd "ros2 topic list" ros2 topic list
run_cmd "ros2 node list" ros2 node list
run_cmd "ros2 service list" ros2 service list
run_cmd "ros2 action list" ros2 action list
for topic in /scan /scan_raw /base_scan /laser_scan /lidar_scan /odom /odom_raw /wheel/odom /odometry /tf /tf_static /cmd_vel /cmd_vel_nav /cmd_vel_safe /imu /stereo/left/image_raw /stereo/right/image_raw /stereo/left/camera_info /stereo/right/camera_info /stereo/depth /stereo/points; do
  run_cmd "ros2 topic info ${topic}" ros2 topic info "${topic}"
done

[ -n "${RUN_DIR}" ] && cp -a "${OUT}" "${RUN_DIR}/" 2>/dev/null || true
echo "report=${OUT}"

