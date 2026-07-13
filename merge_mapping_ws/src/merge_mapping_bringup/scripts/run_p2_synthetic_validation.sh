#!/usr/bin/env bash
set -euo pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4_merge_Mapping"
WS="${ROOT}/merge_mapping_ws"
LOG_DIR="${ROOT}/merge_mapping_analysis/p2_runtime/logs"
mkdir -p "${LOG_DIR}" "${ROOT}/merge_mapping_runtime/maps"
LOG="${LOG_DIR}/run_p2_synthetic_validation.log"
STATUS="${LOG_DIR}/synthetic_validation_status.env"
export ROS_LOG_DIR="${LOG_DIR}/ros_logs"
export COLCON_TRACE="${COLCON_TRACE:-}"
mkdir -p "${ROS_LOG_DIR}"

exec > >(tee "${LOG}") 2>&1
echo "P2 synthetic validation started: $(date -Is)"
echo "SYNTHETIC_SOURCE_ONLY_FOR_P2_ADAPTER_TEST"
echo "real_robot_connected=NO"
echo "real_cmd_vel_published=NO"
echo "nav2_started=NO"
echo "explore_lite_started=NO"

cd "${WS}"
if [ ! -f install/setup.bash ]; then
  echo "install/setup.bash missing; run colcon build first"
  echo "synthetic_source_validation=FAIL" > "${STATUS}"
  exit 0
fi
set +u
# shellcheck disable=SC1091
source install/setup.bash
set -u

set +e
ros2 launch merge_mapping_bringup p2_adapter_runtime_validation.launch.py \
  source_mode:=synthetic start_adapter:=true start_synthetic_source:=true \
  start_fast_livo:=false start_bag_replay:=false start_nav2:=false \
  start_explore:=false start_rviz:=false publish_cmd_vel:=false \
  > "${LOG_DIR}/p2_synthetic_launch.log" 2>&1 &
LAUNCH_PID=$!
set -e
cleanup() {
  if kill -0 "${LAUNCH_PID}" >/dev/null 2>&1; then
    kill "${LAUNCH_PID}" >/dev/null 2>&1 || true
    sleep 1
    kill -9 "${LAUNCH_PID}" >/dev/null 2>&1 || true
  fi
}
trap cleanup EXIT

sleep 8
echo "Running topic contract check"
"${ROOT}/merge_mapping_ws/src/merge_mapping_bringup/scripts/run_p2_topic_contract_check.sh" || true
echo "Running TF closure check"
"${ROOT}/merge_mapping_ws/src/merge_mapping_bringup/scripts/run_p2_tf_closure_check.sh" || true
echo "Running /map derived map check"
set +e
"${ROOT}/merge_mapping_ws/src/merge_mapping_bringup/scripts/p2_check_map_once.py" /map 8 > "${LOG_DIR}/map_check.txt" 2>&1
MAP_RC=$?
"${ROOT}/merge_mapping_ws/src/merge_mapping_bringup/scripts/p2_check_map_once.py" /ground/map_2d 8 > "${LOG_DIR}/ground_map_2d_check.txt" 2>&1
GROUND_MAP_RC=$?
set -e
cat "${LOG_DIR}/map_check.txt" || true
cat "${LOG_DIR}/ground_map_2d_check.txt" || true
echo "Running map save check"
"${ROOT}/merge_mapping_ws/src/merge_mapping_bringup/scripts/run_p2_map_save_check.sh" || true

topic_status="$(grep -h '^topic_contract_check=' "${LOG_DIR}/topic_contract_status.env" 2>/dev/null | tail -1 | cut -d= -f2 || echo FAIL)"
tf_nav="$(grep -h '^tf_nav2_compat_closure=' "${LOG_DIR}/tf_closure_status.env" 2>/dev/null | tail -1 | cut -d= -f2 || echo FAIL)"
save_status="$(grep -h '^map3d_save_check=' "${LOG_DIR}/map_save_status.env" 2>/dev/null | tail -1 | cut -d= -f2 || echo FAIL)"
map_status=FAIL
if [ "${MAP_RC}" -eq 0 ] && [ "${GROUND_MAP_RC}" -eq 0 ]; then
  map_status=PASS
elif [ "${MAP_RC}" -eq 0 ] || [ "${GROUND_MAP_RC}" -eq 0 ]; then
  map_status=PARTIAL
fi
result=FAIL
if [ "${topic_status}" = "PASS" ] && [ "${map_status}" = "PASS" ] && [ "${save_status}" = "PASS" ]; then
  result=PASS
elif [ "${topic_status}" = "PASS" ] || [ "${topic_status}" = "PARTIAL" ] || [ "${map_status}" = "PASS" ] || [ "${save_status}" = "PASS" ]; then
  result=PARTIAL
fi
{
  echo "synthetic_source_used=YES"
  echo "synthetic_source_validation=${result}"
  echo "topic_contract_check=${topic_status}"
  echo "tf_nav2_compat_closure=${tf_nav}"
  echo "derived_2d_map_check=${map_status}"
  echo "map3d_save_check=${save_status}"
} > "${STATUS}"
echo "synthetic_source_validation=${result}"
