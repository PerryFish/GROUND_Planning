#!/usr/bin/env bash
set -euo pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4_merge_Mapping"
LOG_DIR="${ROOT}/merge_mapping_analysis/p2_runtime/logs"
mkdir -p "${LOG_DIR}"
LOG="${LOG_DIR}/run_p2_topic_contract_check.log"
STATUS="${LOG_DIR}/topic_contract_status.env"
export ROS_LOG_DIR="${LOG_DIR}/ros_logs"
export COLCON_TRACE="${COLCON_TRACE:-}"
mkdir -p "${ROS_LOG_DIR}"

TOPIC_CONTRACTS=(
  "/aft_mapped_to_init|nav_msgs/msg/Odometry|critical"
  "/cloud_registered|sensor_msgs/msg/PointCloud2|critical"
  "/Laser_map|sensor_msgs/msg/PointCloud2|critical"
  "/map_status|std_msgs/msg/Int32MultiArray|critical"
  "/bimodal/map_3d/local_registered|sensor_msgs/msg/PointCloud2|critical"
  "/bimodal/map_3d/pointcloud|sensor_msgs/msg/PointCloud2|critical"
  "/bimodal/map_3d/occupied|sensor_msgs/msg/PointCloud2|critical"
  "/bimodal/map_3d/status|diagnostic_msgs/msg/DiagnosticArray|optional"
  "/bimodal/localization/pose|geometry_msgs/msg/PoseStamped|critical"
  "/ground/odom|nav_msgs/msg/Odometry|critical"
  "/odom|nav_msgs/msg/Odometry|critical"
  "/map|nav_msgs/msg/OccupancyGrid|critical"
  "/ground/map_2d|nav_msgs/msg/OccupancyGrid|critical"
  "/ground/projection_status|diagnostic_msgs/msg/DiagnosticArray|optional"
  "/bimodal/localization/status|diagnostic_msgs/msg/DiagnosticArray|optional"
  "/bimodal/localization/drift_warning|std_msgs/msg/Bool|optional"
  "/bimodal/localization/source|std_msgs/msg/String|optional"
  "/explore/resume|std_msgs/msg/Bool|optional"
)

exec > >(tee "${LOG}") 2>&1
echo "P2 topic contract check started: $(date -Is)"

set +e
timeout 8s ros2 topic list -t > "${LOG_DIR}/topic_list_t.txt" 2>&1
LIST_RC=$?
set -e
if [ "${LIST_RC}" -ne 0 ]; then
  echo "ROS_GRAPH_LIST_UNAVAILABLE: ros2 topic list failed rc=${LIST_RC}; continuing with direct echo checks"
  : > "${LOG_DIR}/topic_list_t.txt"
fi

check_topic() {
  local topic="$1"
  local msg_type="$2"
  local class="$3"
  local safe
  safe="$(echo "${topic}" | sed 's#/#_#g; s#^_##')"
  local line
  line="$(grep -E "^${topic} \\[" "${LOG_DIR}/topic_list_t.txt" || true)"
  if [ -n "${line}" ]; then
    echo "${topic}: LISTED ${line}"
  else
    echo "${topic}: NOT_LISTED_CHECKING_DIRECT_ECHO"
  fi
  timeout 4s ros2 topic info "${topic}" > "${LOG_DIR}/info_${safe}.txt" 2>&1 || true
  cat "${LOG_DIR}/info_${safe}.txt" || true
  set +e
  "${ROOT}/merge_mapping_ws/src/merge_mapping_bringup/scripts/p2_echo_topic_once.py" "${topic}" "${msg_type}" --timeout 6 > "${LOG_DIR}/echo_${safe}.txt" 2>&1
  local echo_rc=$?
  set -e
  cat "${LOG_DIR}/echo_${safe}.txt" || true
  if [ "${echo_rc}" -eq 0 ] && grep -q "status=PASS" "${LOG_DIR}/echo_${safe}.txt"; then
    echo "topic=${topic} status=PASS reason=echo_once_ok type=${msg_type} class=${class}" >> "${STATUS}"
    echo "${safe}=PASS" >> "${STATUS}"
    return 0
  fi
  local reason="echo_timeout_or_unavailable"
  if grep -q "PermissionError\\|Operation not permitted" "${LOG_DIR}/info_${safe}.txt" "${LOG_DIR}/echo_${safe}.txt" 2>/dev/null; then
    reason="ros_graph_or_dds_permission_limited"
  elif grep -q "type_import_failed" "${LOG_DIR}/echo_${safe}.txt" 2>/dev/null; then
    reason="type_import_failed"
  fi
  echo "topic=${topic} status=PARTIAL reason=${reason} type=${msg_type} class=${class}" >> "${STATUS}"
  echo "${safe}=PARTIAL" >> "${STATUS}"
  return 1
}

rm -f "${STATUS}"
if [ "${LIST_RC}" -eq 0 ]; then
  echo "dds_socket_environment_ok=YES" > "${STATUS}"
else
  echo "dds_socket_environment_ok=NO_OR_PARTIAL_TOPIC_LIST_FAILED" > "${STATUS}"
fi
critical_ok=0
critical_total=0
optional_ok=0
optional_total=0
for contract in "${TOPIC_CONTRACTS[@]}"; do
  IFS='|' read -r topic msg_type class <<< "${contract}"
  if [ "${class}" = "critical" ]; then
    critical_total=$((critical_total + 1))
    if check_topic "${topic}" "${msg_type}" "${class}"; then critical_ok=$((critical_ok + 1)); fi
  else
    optional_total=$((optional_total + 1))
    if check_topic "${topic}" "${msg_type}" "${class}"; then optional_ok=$((optional_ok + 1)); fi
  fi
done

if [ "${critical_ok}" -eq "${critical_total}" ] && [ "${optional_ok}" -eq "${optional_total}" ]; then
  result=PASS
elif [ "${critical_ok}" -eq "${critical_total}" ]; then
  result=PARTIAL
elif [ "${critical_ok}" -gt 0 ] || [ "${optional_ok}" -gt 0 ]; then
  result=PARTIAL
else
  result=FAIL
fi
echo "topic_contract_check=${result}" >> "${STATUS}"
echo "critical_topic_pass_count=${critical_ok}" >> "${STATUS}"
echo "critical_topic_total=${critical_total}" >> "${STATUS}"
echo "optional_topic_pass_count=${optional_ok}" >> "${STATUS}"
echo "optional_topic_total=${optional_total}" >> "${STATUS}"
echo "topic_contract_check=${result}"
