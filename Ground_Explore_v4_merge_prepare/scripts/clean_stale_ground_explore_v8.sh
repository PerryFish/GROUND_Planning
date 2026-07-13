#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LATEST="${ROOT}/test-log/latest"
RUN_DIR="${GROUND_EXPLORE_RUN_DIR:-${LATEST}}"
if [ -L "${RUN_DIR}" ]; then RUN_DIR="$(readlink -f "${RUN_DIR}")"; fi
mkdir -p "${RUN_DIR}/logs" "${ROOT}/test-log"
[ -e "${LATEST}" ] || ln -s "${RUN_DIR}" "${LATEST}" 2>/dev/null || true
SUMMARY="${RUN_DIR}/clean_stale_ground_explore_v8_summary.md"
SELF_PID="$$"
CALLER_PID="${PPID:-0}"
declare -a TARGET_PIDS=()
declare -a KILLED_PIDS=()

add_pid() {
  local pid="$1" cmd
  [ -n "${pid}" ] || return 0
  [ "${pid}" = "${SELF_PID}" ] && return 0
  [ "${pid}" = "${CALLER_PID}" ] && return 0
  cmd="$(ps -p "${pid}" -o command= 2>/dev/null || true)"
  [ -n "${cmd}" ] || return 0
  case "${cmd}" in *codex*|*Code*Codex*) return 0 ;; esac
  case " ${TARGET_PIDS[*]:-} " in *" ${pid} "*) return 0 ;; esac
  TARGET_PIDS+=("${pid}")
}

collect_pattern() {
  local pattern="$1" pid
  while read -r pid; do add_pid "${pid}"; done < <(pgrep -f -- "${pattern}" 2>/dev/null || true)
}

collect_name() {
  local name="$1" pid
  while read -r pid; do add_pid "${pid}"; done < <(pgrep -x -- "${name}" 2>/dev/null || true)
}

collect_pattern "Ground_Explore_v4.*host_run_"
collect_pattern "host_run_.*visual.*explore.*v[2-8]"
collect_pattern "robot_state_publisher_tb3_waffle_v3.launch.py"
collect_pattern "robot_state_publisher.*turtlebot3|robot_state_publisher.*Ground_Explore_v4"
collect_pattern "slam_toolbox|async_slam_toolbox_node|sync_slam_toolbox_node"
collect_pattern "nav2_container|lifecycle_manager|controller_server|planner_server|bt_navigator"
collect_pattern "world_only.model|tb3_simulation_center_spawn_v4.launch.py|tb3_simulation_launch.py|spawn_entity.py"
collect_pattern "explore_lite|explore.launch.py"
collect_name "gzserver"
collect_name "gzclient"
collect_name "rviz2"

for pid in "${TARGET_PIDS[@]:-}"; do
  kill -TERM "${pid}" >/dev/null 2>&1 || true
  KILLED_PIDS+=("${pid}")
done
sleep 3
for pid in "${TARGET_PIDS[@]:-}"; do
  if kill -0 "${pid}" >/dev/null 2>&1; then
    kill -KILL "${pid}" >/dev/null 2>&1 || true
  fi
done
sleep 1

remaining="$(pgrep -af "Ground_Explore_v4|gazebo|gzserver|gzclient|rviz2|nav2|slam_toolbox|robot_state_publisher|explore" 2>/dev/null | grep -v -E "codex|${SELF_PID}|${CALLER_PID}" || true)"
remaining_suspicious_pid_count="$(printf '%s\n' "${remaining}" | awk 'NF {c++} END {print c+0}')"
killed_pid_count="${#KILLED_PIDS[@]}"
result=PASS
recommended_action=CONTINUE
if [ "${remaining_suspicious_pid_count}" -gt 0 ]; then
  result=PARTIAL
  recommended_action=CHECK_REMAINING_PIDS_BEFORE_GUI_RUN
fi

cat >"${SUMMARY}" <<EOF
# Clean Stale Ground Explore V8 Summary

generated_at=$(date -Is)
clean_stale_processes_v8=${result}
killed_pid_count=${killed_pid_count}
killed_pids=${KILLED_PIDS[*]:-NONE}
remaining_suspicious_pid_count=${remaining_suspicious_pid_count}
remaining_suspicious_pids=$(printf '%s' "${remaining}" | tr '\n' ';' | sed 's/[[:space:]]\\+/ /g')
recommended_action=${recommended_action}
EOF
cat "${SUMMARY}"
