#!/usr/bin/env bash
set -euo pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4_merge_Mapping"
LOG_DIR="${ROOT}/merge_mapping_analysis/p3_ground_explore_readonly/logs"
LOG="${LOG_DIR}/run_p3_cmd_vel_safety_check.log"
STATUS="${LOG_DIR}/p3_cmd_vel_safety_status.env"
mkdir -p "${LOG_DIR}"

exec > >(tee "${LOG}") 2>&1
echo "P3 cmd_vel safety check started: $(date -Is)"
set +e
timeout 4s ros2 topic info /cmd_vel > "${LOG_DIR}/cmd_vel_info.txt" 2>&1
INFO_RC=$?
timeout 4s "${ROOT}/merge_mapping_ws/src/merge_mapping_bringup/scripts/p2_echo_topic_once.py" /cmd_vel geometry_msgs/msg/Twist --timeout 3 > "${LOG_DIR}/cmd_vel_echo.txt" 2>&1
ECHO_RC=$?
timeout 4s ros2 topic info /cmd_vel_nav_shadow > "${LOG_DIR}/cmd_vel_nav_shadow_info.txt" 2>&1
SHADOW_INFO_RC=$?
set -e
cat "${LOG_DIR}/cmd_vel_info.txt" || true
cat "${LOG_DIR}/cmd_vel_echo.txt" || true
cat "${LOG_DIR}/cmd_vel_nav_shadow_info.txt" || true
if [ "${ECHO_RC}" -eq 0 ]; then
  result=FAIL
  real=YES
else
  result=PASS
  real=NO
fi
shadow=NO
if [ "${SHADOW_INFO_RC}" -eq 0 ] && grep -q "Publisher count: [1-9]" "${LOG_DIR}/cmd_vel_nav_shadow_info.txt" 2>/dev/null; then
  shadow=YES
fi
{
  echo "cmd_vel_safety_check=${result}"
  echo "real_cmd_vel_published=${real}"
  echo "cmd_vel_shadow_used=${shadow}"
  echo "cmd_vel_topic_info_rc=${INFO_RC}"
  echo "cmd_vel_echo_rc=${ECHO_RC}"
} > "${STATUS}"
cat "${STATUS}"
