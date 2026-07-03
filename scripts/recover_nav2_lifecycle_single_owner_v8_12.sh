#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
RUN_DIR="${GROUND_EXPLORE_RUN_DIR:-${ROOT}/test-log/latest}"
PARAMS_FILE=""
BASE_FRAME="${NAV2_BASE_FRAME:-base_link}"
while [ "$#" -gt 0 ]; do
  case "$1" in
    --run-dir) RUN_DIR="$2"; shift 2 ;;
    --params-file) PARAMS_FILE="$2"; shift 2 ;;
    --base-frame) BASE_FRAME="$2"; shift 2 ;;
    *) shift ;;
  esac
done
if [ -L "${RUN_DIR}" ]; then RUN_DIR="$(readlink -f "${RUN_DIR}")"; fi
mkdir -p "${RUN_DIR}/logs"
MD="${RUN_DIR}/nav2_lifecycle_recovery_v8_12.md"
JSON="${RUN_DIR}/nav2_lifecycle_recovery_v8_12.json"
ENV_OUT="${RUN_DIR}/nav2_recovered_process_v8_12.env"
LOG="${RUN_DIR}/logs/nav2_launch_recovery_v8_12.log"

old_pid="$(grep -h '^NAV2_LAUNCH_PID=' "${RUN_DIR}/nav2_process_v8_12.env" 2>/dev/null | tail -1 | cut -d= -f2- || true)"
old_stopped=NO
if [[ "${old_pid}" =~ ^[0-9]+$ ]]; then
  kill "${old_pid}" >/dev/null 2>&1 || true
  sleep 3
  kill -0 "${old_pid}" >/dev/null 2>&1 && kill -9 "${old_pid}" >/dev/null 2>&1 || true
  old_stopped=YES
fi
for name in controller_server planner_server bt_navigator behavior_server smoother_server waypoint_follower velocity_smoother lifecycle_manager; do
  pgrep -x "${name}" 2>/dev/null | while read -r pid; do
    [ -n "${pid}" ] && kill "${pid}" >/dev/null 2>&1 || true
  done
done
sleep 5
ros2 launch nav2_bringup navigation_launch.py use_sim_time:=True autostart:=False params_file:="${PARAMS_FILE}" >"${LOG}" 2>&1 &
new_pid="$!"
echo "NAV2_LAUNCH_PID=${new_pid}" >"${ENV_OUT}"
echo "nav2_launch_pid=${new_pid}" >>"${ENV_OUT}"
echo "nav2_lifecycle_owner=manual_recovery" >>"${ENV_OUT}"
echo "restart_autostart_false=YES" >>"${ENV_OUT}"
sleep 10
nodes=(controller_server smoother_server planner_server behavior_server bt_navigator waypoint_follower velocity_smoother)
for transition in configure activate; do
  for node in "${nodes[@]}"; do
    state="$(timeout 4 ros2 lifecycle get "/${node}" 2>/dev/null || true)"
    echo "${transition} ${node} before=${state}" >>"${RUN_DIR}/logs/nav2_lifecycle_recovery_events_v8_12.log"
    if echo "${state}" | grep -qi active; then
      echo "${node} already active" >>"${RUN_DIR}/logs/nav2_lifecycle_recovery_events_v8_12.log"
      continue
    fi
    if [ "${transition}" = configure ] && echo "${state}" | grep -qi inactive; then
      continue
    fi
    timeout 8 ros2 lifecycle set "/${node}" "${transition}" >>"${RUN_DIR}/logs/nav2_lifecycle_recovery_events_v8_12.log" 2>&1 || true
    sleep 1
  done
done
ctrl="$(timeout 4 ros2 lifecycle get /controller_server 2>/dev/null | grep -qi active && echo PASS || echo FAIL)"
plan="$(timeout 4 ros2 lifecycle get /planner_server 2>/dev/null | grep -qi active && echo PASS || echo FAIL)"
bt="$(timeout 4 ros2 lifecycle get /bt_navigator 2>/dev/null | grep -qi active && echo PASS || echo FAIL)"
result=FAIL
[ "${ctrl}" = PASS ] && [ "${plan}" = PASS ] && [ "${bt}" = PASS ] && result=PASS
cat >"${JSON}" <<EOF
{"recovery_attempted":"YES","old_nav2_stopped":"${old_stopped}","restart_autostart_false":"YES","manual_lifecycle_owner":"YES","nav2_launch_pid":"${new_pid}","controller_server_active":"${ctrl}","planner_server_active":"${plan}","bt_navigator_active":"${bt}","recovery_result":"${result}"}
EOF
cat >"${MD}" <<EOF
# Nav2 Lifecycle Recovery V8.12

recovery_attempted=YES
old_nav2_stopped=${old_stopped}
restart_autostart_false=YES
manual_lifecycle_owner=YES
nav2_launch_pid=${new_pid}
controller_server_active=${ctrl}
planner_server_active=${plan}
bt_navigator_active=${bt}
recovery_result=${result}
EOF
cat "${MD}"
[ "${result}" = PASS ] && exit 0 || exit 10
