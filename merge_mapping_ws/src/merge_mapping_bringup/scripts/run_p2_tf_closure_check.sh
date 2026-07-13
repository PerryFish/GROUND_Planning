#!/usr/bin/env bash
set -euo pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4_merge_Mapping"
LOG_DIR="${ROOT}/merge_mapping_analysis/p2_runtime/logs"
mkdir -p "${LOG_DIR}"
LOG="${LOG_DIR}/run_p2_tf_closure_check.log"
STATUS="${LOG_DIR}/tf_closure_status.env"
export ROS_LOG_DIR="${LOG_DIR}/ros_logs"
export COLCON_TRACE="${COLCON_TRACE:-}"
mkdir -p "${ROS_LOG_DIR}"

exec > >(tee "${LOG}") 2>&1
echo "P2 TF closure check started: $(date -Is)"

check_tf() {
  local parent="$1"
  local child="$2"
  local name="$3"
  local safe="${name}"
  set +e
  timeout 5s ros2 run tf2_ros tf2_echo "${parent}" "${child}" > "${LOG_DIR}/tf_${safe}.txt" 2>&1
  local rc=$?
  set -e
  if grep -q "Translation:" "${LOG_DIR}/tf_${safe}.txt"; then
    echo "${parent} -> ${child}: PASS"
    echo "${safe}=PASS" >> "${STATUS}"
    return 0
  fi
  if [ "${rc}" -eq 124 ]; then
    echo "${parent} -> ${child}: TF_TIMEOUT"
  else
    echo "${parent} -> ${child}: FAIL rc=${rc}"
  fi
  echo "${safe}=FAIL" >> "${STATUS}"
  return 1
}

rm -f "${STATUS}"
nav_ok=0
bi_ok=0
check_tf map base_link nav2_map_base && nav_ok=$((nav_ok + 1)) || true
check_tf odom base_link nav2_odom_base && nav_ok=$((nav_ok + 1)) || true
check_tf base_link base_footprint nav2_base_footprint && nav_ok=$((nav_ok + 1)) || true
check_tf bimodal/map ground/base_link bimodal_map_base && bi_ok=$((bi_ok + 1)) || true
check_tf ground/odom ground/base_link bimodal_odom_base && bi_ok=$((bi_ok + 1)) || true
check_tf ground/base_link ground/base_footprint bimodal_base_footprint && bi_ok=$((bi_ok + 1)) || true

nav_result=FAIL
bi_result=FAIL
[ "${nav_ok}" -eq 3 ] && nav_result=PASS || { [ "${nav_ok}" -gt 0 ] && nav_result=PARTIAL; }
[ "${bi_ok}" -eq 3 ] && bi_result=PASS || { [ "${bi_ok}" -gt 0 ] && bi_result=PARTIAL; }
echo "tf_nav2_compat_closure=${nav_result}" >> "${STATUS}"
echo "tf_bimodal_ground_closure=${bi_result}" >> "${STATUS}"
echo "tf_nav2_compat_closure=${nav_result}"
echo "tf_bimodal_ground_closure=${bi_result}"
