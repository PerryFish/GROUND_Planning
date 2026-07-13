#!/usr/bin/env bash
set -euo pipefail
ROOT="/home/nuaa/ZHY/Ground_Explore_v4_merge_Mapping"
LOG_DIR="${ROOT}/merge_mapping_analysis/p5_real_runtime/logs"
mkdir -p "${LOG_DIR}"
LOG="${LOG_DIR}/run_p5_cmd_vel_safety_check.log"
STATUS="${LOG_DIR}/p5_cmd_vel_safety_status.env"
exec > >(tee "${LOG}") 2>&1
echo "P5 cmd_vel safety check started: $(date -Is)"
set +e
timeout 4s ros2 topic info /cmd_vel > "${LOG_DIR}/p5_cmd_vel_info.txt" 2>&1
INFO_RC=$?
timeout 3s ros2 topic echo /cmd_vel --once > "${LOG_DIR}/p5_cmd_vel_echo.txt" 2>&1
ECHO_RC=$?
timeout 4s ros2 topic info /cmd_vel_nav_shadow > "${LOG_DIR}/p5_cmd_vel_nav_shadow_info.txt" 2>&1
SHADOW_INFO_RC=$?
timeout 3s ros2 topic echo /cmd_vel_nav_shadow --once > "${LOG_DIR}/p5_cmd_vel_nav_shadow_echo.txt" 2>&1
SHADOW_ECHO_RC=$?
set -e
real_cmd_vel_published=NO
if grep -Eq "Publisher count: [1-9]" "${LOG_DIR}/p5_cmd_vel_info.txt"; then
  real_cmd_vel_published=YES
fi
if [ "${real_cmd_vel_published}" = "YES" ]; then status=FAIL; else status=PASS; fi
{
  echo "cmd_vel_safety_check=${status}"
  echo "real_cmd_vel_published=${real_cmd_vel_published}"
  echo "cmd_vel_topic_info_rc=${INFO_RC}"
  echo "cmd_vel_echo_rc=${ECHO_RC}"
  echo "cmd_vel_nav_shadow_info_rc=${SHADOW_INFO_RC}"
  echo "cmd_vel_nav_shadow_echo_rc=${SHADOW_ECHO_RC}"
} > "${STATUS}"
cat "${STATUS}"
[ "${status}" = "PASS" ]

