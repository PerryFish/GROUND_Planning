#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LATEST="${ROOT}/test-log/latest"
RUN_DIR="${GROUND_EXPLORE_RUN_DIR:-${LATEST}}"
if [ -L "${RUN_DIR}" ]; then RUN_DIR="$(readlink -f "${RUN_DIR}")"; fi
mkdir -p "${RUN_DIR}/logs" "${ROOT}/test-log"
[ -e "${LATEST}" ] || ln -s "${RUN_DIR}" "${LATEST}" 2>/dev/null || true
SUMMARY="${RUN_DIR}/emergency_stop_ground_v8_1_summary.md"
SELF_PID="$$"
CALLER_PID="${PPID:-0}"
declare -a KILLED=()

add_and_kill() {
  local pid="$1" cmd
  [ -n "${pid}" ] || return 0
  [ "${pid}" = "${SELF_PID}" ] && return 0
  [ "${pid}" = "${CALLER_PID}" ] && return 0
  cmd="$(ps -p "${pid}" -o command= 2>/dev/null || true)"
  [ -n "${cmd}" ] || return 0
  case "${cmd}" in *codex*|*Code*Codex*) return 0 ;; esac
  kill -TERM "${pid}" >/dev/null 2>&1 || true
  KILLED+=("${pid}")
}

collect_round() {
  local pid
  while read -r pid; do add_and_kill "${pid}"; done < <(pgrep -f "Ground_Explore_v4|host_run_stable_lock_rviz_nav2_explore_v8_1.sh|search_stable_lock_pose_v8_1.sh|evaluate_tb3_stable_lock_pose_v8_1.py|robot_state_publisher|slam_toolbox|nav2_container|lifecycle_manager|map_saver_server|rviz2|explore_lite|explore.launch.py|spawn_entity.py" 2>/dev/null || true)
  while read -r pid; do add_and_kill "${pid}"; done < <(pgrep -x gzserver 2>/dev/null || true)
  while read -r pid; do add_and_kill "${pid}"; done < <(pgrep -x gzclient 2>/dev/null || true)
}

if command -v ros2 >/dev/null 2>&1; then
  timeout 3 ros2 topic pub --once /cmd_vel geometry_msgs/msg/Twist "{linear: {x: 0.0, y: 0.0, z: 0.0}, angular: {x: 0.0, y: 0.0, z: 0.0}}" >/dev/null 2>&1 || true
fi

for _ in 1 2 3; do
  collect_round
  sleep 2
done
for pid in "${KILLED[@]:-}"; do
  kill -0 "${pid}" >/dev/null 2>&1 && kill -KILL "${pid}" >/dev/null 2>&1 || true
done
sleep 1

remaining="$(pgrep -af "Ground_Explore_v4|gazebo|gzserver|gzclient|rviz2|nav2|slam_toolbox|robot_state_publisher|explore|map_saver_server|lifecycle_manager" 2>/dev/null | grep -v -E "codex|${SELF_PID}|${CALLER_PID}|emergency_stop_ground_v8_1.sh" || true)"
remaining_count="$(printf '%s\n' "${remaining}" | awk 'NF {c++} END {print c+0}')"
result=PASS
[ "${remaining_count}" -gt 0 ] && result=PARTIAL
cat >"${SUMMARY}" <<EOF
# Emergency Stop Ground V8.1 Summary

generated_at=$(date -Is)
clean_stale_processes_v8_1=${result}
emergency_stop_ground_v8_1=${result}
killed_pid_count=${#KILLED[@]}
killed_pids=${KILLED[*]:-NONE}
remaining_suspicious_pid_count=${remaining_count}
remaining_suspicious_pids=$(printf '%s' "${remaining}" | tr '\n' ';' | sed 's/[[:space:]]\\+/ /g')
EOF
cat "${SUMMARY}"
