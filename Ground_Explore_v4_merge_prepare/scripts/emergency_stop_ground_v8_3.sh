#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LATEST="${ROOT}/test-log/latest"
RUN_DIR="${GROUND_EXPLORE_RUN_DIR:-${LATEST}}"
if [ -L "${RUN_DIR}" ]; then RUN_DIR="$(readlink -f "${RUN_DIR}")"; fi
mkdir -p "${RUN_DIR}/logs" "${ROOT}/test-log"
[ -e "${LATEST}" ] || ln -s "${RUN_DIR}" "${LATEST}" 2>/dev/null || true
SUMMARY="${RUN_DIR}/emergency_stop_ground_v8_3_summary.md"
SELF_PID="$$"; CALLER_PID="${PPID:-0}"
KEEP_CALLER_CHILDREN="${GROUND_EXPLORE_KEEP_CALLER_CHILDREN:-NO}"
declare -a KILLED=()

timeout 3 ros2 topic pub --once /cmd_vel geometry_msgs/msg/Twist "{linear: {x: 0.0}, angular: {z: 0.0}}" >/dev/null 2>&1 || true
kill_pid() {
  local pid="$1" cmd
  [ -n "${pid}" ] || return 0
  [ "${pid}" = "${SELF_PID}" ] && return 0
  [ "${pid}" = "${CALLER_PID}" ] && return 0
  if [ "${KEEP_CALLER_CHILDREN}" = "YES" ]; then
    local target_ppid
    target_ppid="$(ps -p "${pid}" -o ppid= 2>/dev/null | tr -d ' ' || true)"
    [ "${target_ppid}" = "${CALLER_PID}" ] && return 0
  fi
  cmd="$(ps -p "${pid}" -o command= 2>/dev/null || true)"
  [ -n "${cmd}" ] || return 0
  case "${cmd}" in *codex*|*Code*Codex*) return 0 ;; esac
  kill -TERM "${pid}" >/dev/null 2>&1 || true
  KILLED+=("${pid}")
}
for _ in 1 2 3; do
  while read -r pid; do kill_pid "${pid}"; done < <(pgrep -f "host_run_no_silent_exit_visual_nav2_explore_v8_3.sh|check_tf_sanity_v8_3.py|send_short_nav2_goal_v8_3.py|run_explore_lite_nav2_v8_3.sh|Ground_Explore_v4|slam_toolbox|nav2_container|lifecycle_manager|robot_state_publisher|explore_lite|rviz2|spawn_entity.py" 2>/dev/null || true)
  while read -r pid; do kill_pid "${pid}"; done < <(pgrep -x gzserver 2>/dev/null || true)
  while read -r pid; do kill_pid "${pid}"; done < <(pgrep -x gzclient 2>/dev/null || true)
  sleep 2
done
for pid in "${KILLED[@]:-}"; do kill -0 "${pid}" >/dev/null 2>&1 && kill -KILL "${pid}" >/dev/null 2>&1 || true; done
remaining="$(pgrep -af "Ground_Explore_v4|gzserver|gzclient|rviz2|nav2|slam_toolbox|robot_state_publisher|explore" 2>/dev/null | grep -v -E "codex|${SELF_PID}|${CALLER_PID}|emergency_stop_ground_v8_3.sh" || true)"
remaining_count="$(printf '%s\n' "${remaining}" | awk 'NF{c++} END{print c+0}')"
result=PASS; [ "${remaining_count}" -gt 0 ] && result=PARTIAL
cat >"${SUMMARY}" <<EOF
emergency_stop_ground_v8_3=${result}
killed_pid_count=${#KILLED[@]}
killed_pids=${KILLED[*]:-NONE}
remaining_suspicious_pid_count=${remaining_count}
remaining_suspicious_pids=$(printf '%s' "${remaining}" | tr '\n' ';')
EOF
cat "${SUMMARY}"
