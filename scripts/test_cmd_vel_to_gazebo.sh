#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LOG_DIR="${ROOT}/test-log/latest"
OUT="${LOG_DIR}/cmd_vel_to_gazebo_test.md"
mkdir -p "${LOG_DIR}"
# shellcheck disable=SC1091
source "${ROOT}/scripts/env_ground_explore.sh" >/dev/null 2>&1 || true

proc_find() {
  local pattern="$1"
  ps -eo pid=,args= | grep -E "${pattern}" | grep -v grep | grep -v bwrap | grep -v codex-linux-sandbox | grep -v "test_cmd_vel_to_gazebo" || true
}
proc_alive() { [ -n "$(proc_find "$1")" ]; }

get_odom_xy() {
  local odom ox oy
  odom="$(timeout 5 ros2 topic echo /odom --once 2>/dev/null || true)"
  ox="$(printf '%s\n' "${odom}" | awk '/position:/{f=1} f && /^[[:space:]]*x:/{print $2; exit}')"
  oy="$(printf '%s\n' "${odom}" | awk '/position:/{f=1} f && /^[[:space:]]*y:/{print $2; exit}')"
  [ -n "${ox}" ] && [ -n "${oy}" ] && printf '%s %s\n' "${ox}" "${oy}"
}

{
  echo "# Ground Explore V4 Cmd Vel To Gazebo Test"
  echo
  echo "Generated: $(date -Iseconds)"
  echo
  echo "safety_scope=TurtleBot3 Gazebo simulation only"
  echo "linear_x_limit=0.05"
  echo "duration_limit_s=3"
  echo
  echo "## Core Process Check"
  echo '```text'
  proc_find "gazebo|gzserver|gzclient"
  echo '```'
} >"${OUT}"

if ! proc_alive "gazebo|gzserver|gzclient"; then
  {
    echo
    echo "core_gazebo_alive=FAIL"
    echo "cmd_vel_to_gazebo_result=FAIL"
    echo "root_cause=Gazebo process is not alive"
  } >>"${OUT}"
  echo "${OUT}"
  exit 0
fi

xy1="$(get_odom_xy || true)"
x1="$(printf '%s\n' "${xy1}" | awk '{print $1}')"
y1="$(printf '%s\n' "${xy1}" | awk '{print $2}')"

timeout 4 ros2 topic pub /cmd_vel geometry_msgs/msg/Twist "{linear: {x: 0.05}, angular: {z: 0.0}}" -r 10 >/tmp/ground_v4_cmd_vel_pub.log 2>&1 || true
timeout 2 ros2 topic pub /cmd_vel geometry_msgs/msg/Twist "{linear: {x: 0.0}, angular: {z: 0.0}}" --once >/tmp/ground_v4_cmd_vel_stop.log 2>&1 || true

xy2="$(get_odom_xy || true)"
x2="$(printf '%s\n' "${xy2}" | awk '{print $1}')"
y2="$(printf '%s\n' "${xy2}" | awk '{print $2}')"
dist="0"
if [ -n "${x1}" ] && [ -n "${x2}" ]; then
  dist="$(awk -v x1="${x1}" -v y1="${y1}" -v x2="${x2}" -v y2="${y2}" 'BEGIN{dx=x2-x1;dy=y2-y1;printf "%.3f", sqrt(dx*dx+dy*dy)}')"
fi

result="FAIL"
if awk -v d="${dist}" 'BEGIN{exit(d>0.01?0:1)}'; then
  result="PASS"
fi

{
  echo
  echo "## Result"
  echo "core_gazebo_alive=PASS"
  echo "initial_odom_xy=${x1:-NA},${y1:-NA}"
  echo "final_odom_xy=${x2:-NA},${y2:-NA}"
  echo "odom_moved_distance_m=${dist}"
  echo "cmd_vel_to_gazebo_result=${result}"
} >>"${OUT}"

echo "${OUT}"
