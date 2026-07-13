#!/usr/bin/env bash
set -euo pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4_merge_Mapping"
MAP_DIR="${ROOT}/merge_mapping_runtime/maps"
LOG_DIR="${ROOT}/merge_mapping_analysis/p2_runtime/logs"
mkdir -p "${LOG_DIR}" "${MAP_DIR}"
LOG="${LOG_DIR}/run_p2_map_save_check.log"
STATUS="${LOG_DIR}/map_save_status.env"
export ROS_LOG_DIR="${LOG_DIR}/ros_logs"
export COLCON_TRACE="${COLCON_TRACE:-}"
mkdir -p "${ROS_LOG_DIR}"

exec > >(tee "${LOG}") 2>&1
echo "P2 map save check started: $(date -Is)"
before_count=$(find "${MAP_DIR}" -maxdepth 1 -type f | wc -l)
set +e
timeout 8s ros2 service call /bimodal/map_3d/save std_srvs/srv/Trigger "{}" > "${LOG_DIR}/map_save_service_call.txt" 2>&1
call_rc=$?
set -e
cat "${LOG_DIR}/map_save_service_call.txt" || true
latest_pcd="$(find "${MAP_DIR}" -maxdepth 1 -type f -name '*.pcd' -printf '%T@ %p\n' 2>/dev/null | sort -nr | awk 'NR==1{print $2}')"
latest_meta="$(find "${MAP_DIR}" -maxdepth 1 -type f -name '*.yaml' -printf '%T@ %p\n' 2>/dev/null | sort -nr | awk 'NR==1{print $2}')"
result=FAIL
if [ "${call_rc}" -eq 0 ] && [ -n "${latest_pcd}" ] && [ -s "${latest_pcd}" ] && [ -n "${latest_meta}" ] && [ -s "${latest_meta}" ]; then
  result=PASS
elif [ -n "${latest_meta}" ] && [ -s "${latest_meta}" ]; then
  result=PARTIAL
fi
{
  echo "map3d_save_check=${result}"
  echo "map3d_save_call_rc=${call_rc}"
  echo "map3d_saved_file=${latest_pcd:-NONE}"
  echo "map3d_saved_metadata=${latest_meta:-NONE}"
} > "${STATUS}"
echo "map3d_save_check=${result}"
echo "map3d_saved_file=${latest_pcd:-NONE}"
