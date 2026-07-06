#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LOG_DIR="${ROOT}/test-log/latest"

while [ "$#" -gt 0 ]; do
  case "$1" in
    --root) ROOT="$2"; shift 2 ;;
    --log-dir) LOG_DIR="$2"; shift 2 ;;
    *) shift ;;
  esac
done

if [ -L "${LOG_DIR}" ]; then LOG_DIR="$(readlink -f "${LOG_DIR}")"; fi
VIS_DIR="${LOG_DIR}/visual_evidence"
GRAPH_DIR="${VIS_DIR}/ros_graph"
LOG_COPY_DIR="${VIS_DIR}/logs"
REPORT="${ROOT}/reports/V8_17_SIM_VALIDATION_VISUAL_EVIDENCE.md"
mkdir -p "${VIS_DIR}" "${GRAPH_DIR}" "${LOG_COPY_DIR}" "${ROOT}/reports"

stable_dir="UNKNOWN"
if [ -s "${LOG_DIR}/stable_run_dir.txt" ]; then stable_dir="$(cat "${LOG_DIR}/stable_run_dir.txt" 2>/dev/null || echo UNKNOWN)"; fi

screenshot_status="NOT_AVAILABLE"
screenshot_file="${VIS_DIR}/screenshot_$(date +%Y%m%d_%H%M%S).png"
if [ -n "${DISPLAY:-}" ]; then
  if command -v gnome-screenshot >/dev/null 2>&1; then
    timeout 15 gnome-screenshot -f "${screenshot_file}" >/dev/null 2>&1 && [ -s "${screenshot_file}" ] && screenshot_status="PASS" || screenshot_status="FAILED_NONFATAL"
  elif command -v import >/dev/null 2>&1; then
    timeout 15 import -window root "${screenshot_file}" >/dev/null 2>&1 && [ -s "${screenshot_file}" ] && screenshot_status="PASS" || screenshot_status="FAILED_NONFATAL"
  elif command -v scrot >/dev/null 2>&1; then
    timeout 15 scrot "${screenshot_file}" >/dev/null 2>&1 && [ -s "${screenshot_file}" ] && screenshot_status="PASS" || screenshot_status="FAILED_NONFATAL"
  elif command -v xfce4-screenshooter >/dev/null 2>&1; then
    timeout 15 xfce4-screenshooter -f -s "${screenshot_file}" >/dev/null 2>&1 && [ -s "${screenshot_file}" ] && screenshot_status="PASS" || screenshot_status="FAILED_NONFATAL"
  fi
fi
[ "${screenshot_status}" = "PASS" ] || rm -f "${screenshot_file}" 2>/dev/null || true

rviz_log_collected="NO"
gazebo_log_collected="NO"
for base in "${LOG_DIR}" "${stable_dir}"; do
  [ -d "${base}" ] || continue
  find "${base}" -maxdepth 4 -type f \( -iname '*rviz*log' -o -iname 'rviz*.md' -o -iname 'rviz*.env' \) -exec cp -a {} "${LOG_COPY_DIR}/" \; 2>/dev/null || true
  find "${base}" -maxdepth 4 -type f \( -iname '*gazebo*' -o -iname '*gzserver*' -o -iname '*gzclient*' \) -exec cp -a {} "${LOG_COPY_DIR}/" \; 2>/dev/null || true
  find "${base}" -maxdepth 2 -type f \( -name '*SUMMARY.md' -o -name 'V8_17_*.md' -o -name '*watchdog*' -o -name '*return_home*' \) -exec cp -a {} "${LOG_COPY_DIR}/" \; 2>/dev/null || true
done
find "${LOG_COPY_DIR}" -type f -iname '*rviz*' | grep -q . && rviz_log_collected="YES"
find "${LOG_COPY_DIR}" -type f \( -iname '*gazebo*' -o -iname '*gzserver*' -o -iname '*gzclient*' \) | grep -q . && gazebo_log_collected="YES"

run_ros_cmd() {
  local name="$1"; shift
  timeout 10 "$@" >"${GRAPH_DIR}/${name}.txt" 2>&1 || true
}

run_ros_cmd topic_list ros2 topic list
run_ros_cmd node_list ros2 node list
run_ros_cmd service_list ros2 service list
run_ros_cmd action_list ros2 action list
run_ros_cmd topic_info_map ros2 topic info /map
run_ros_cmd topic_info_scan ros2 topic info /scan
run_ros_cmd topic_info_odom ros2 topic info /odom
run_ros_cmd topic_info_cmd_vel ros2 topic info /cmd_vel
run_ros_cmd echo_odom_once ros2 topic echo /odom --once
run_ros_cmd echo_cmd_vel_once ros2 topic echo /cmd_vel --once
run_ros_cmd echo_map_once ros2 topic echo /map --once

ros_graph_snapshot_collected="NO"
[ -s "${GRAPH_DIR}/topic_list.txt" ] && ros_graph_snapshot_collected="YES"

visual_evidence_collected="NO"
if [ "${screenshot_status}" = "PASS" ] && [ "${ros_graph_snapshot_collected}" = "YES" ]; then
  visual_evidence_collected="YES"
elif [ "${screenshot_status}" != "NOT_AVAILABLE" ] || [ "${rviz_log_collected}" = "YES" ] || [ "${gazebo_log_collected}" = "YES" ] || [ "${ros_graph_snapshot_collected}" = "YES" ]; then
  visual_evidence_collected="PARTIAL"
fi

cat >"${REPORT}" <<EOF
# V8.17 Simulation Validation Visual Evidence

generated_at=$(date -Is)
root=${ROOT}
log_dir=${LOG_DIR}
stable_run_dir=${stable_dir}

visual_evidence_collected=${visual_evidence_collected}
screenshot_status=${screenshot_status}
rviz_log_collected=${rviz_log_collected}
gazebo_log_collected=${gazebo_log_collected}
ros_graph_snapshot_collected=${ros_graph_snapshot_collected}
screenshot_dir=${VIS_DIR}
ros_graph_dir=${GRAPH_DIR}
copied_log_dir=${LOG_COPY_DIR}
EOF

cp -a "${REPORT}" "${LOG_DIR}/V8_17_SIM_VALIDATION_VISUAL_EVIDENCE.md" 2>/dev/null || true
exit 0

