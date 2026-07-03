#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LATEST="${ROOT}/test-log/latest"
RUN_DIR="${GROUND_EXPLORE_RUN_DIR:-${LATEST}}"
if [ -L "${RUN_DIR}" ]; then RUN_DIR="$(readlink -f "${RUN_DIR}")"; fi
mkdir -p "${RUN_DIR}/logs" "${ROOT}/test-log"
[ -e "${LATEST}" ] || ln -s "${RUN_DIR}" "${LATEST}" 2>/dev/null || true
SUMMARY="${RUN_DIR}/emergency_stop_ground_v8_summary.md"
SELF_PID="$$"
CALLER_PID="${PPID:-0}"
declare -a TARGET_PIDS=()
declare -a KILLED_PIDS=()

if command -v ros2 >/dev/null 2>&1; then
  timeout 3 ros2 topic pub --once /cmd_vel geometry_msgs/msg/Twist "{linear: {x: 0.0, y: 0.0, z: 0.0}, angular: {x: 0.0, y: 0.0, z: 0.0}}" >/dev/null 2>&1 || true
fi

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
collect_pattern() { local p="$1" pid; while read -r pid; do add_pid "${pid}"; done < <(pgrep -f -- "${p}" 2>/dev/null || true); }
collect_name() { local n="$1" pid; while read -r pid; do add_pid "${pid}"; done < <(pgrep -x -- "${n}" 2>/dev/null || true); }

collect_pattern "host_run_bounded_physics_first_visual_explore_v8.sh|search_bounded_inplace_respawn_pose_v8.sh|evaluate_tb3_bounded_physics_pose_v8.py"
collect_pattern "Ground_Explore_v4.*host_run_"
collect_pattern "slam_toolbox|nav2_container|lifecycle_manager|controller_server|planner_server|bt_navigator"
collect_pattern "robot_state_publisher|explore_lite|explore.launch.py|spawn_entity.py"
collect_name "gzserver"
collect_name "gzclient"
collect_name "rviz2"

for pid in "${TARGET_PIDS[@]:-}"; do
  kill -TERM "${pid}" >/dev/null 2>&1 || true
  KILLED_PIDS+=("${pid}")
done
sleep 3
for pid in "${TARGET_PIDS[@]:-}"; do
  kill -0 "${pid}" >/dev/null 2>&1 && kill -KILL "${pid}" >/dev/null 2>&1 || true
done

remaining="$(pgrep -af "Ground_Explore_v4|gazebo|gzserver|gzclient|rviz2|nav2|slam_toolbox|robot_state_publisher|explore" 2>/dev/null | grep -v -E "codex|${SELF_PID}|${CALLER_PID}" || true)"
remaining_count="$(printf '%s\n' "${remaining}" | awk 'NF {c++} END {print c+0}')"
result=PASS
[ "${remaining_count}" -gt 0 ] && result=PARTIAL
cat >"${SUMMARY}" <<EOF
# Emergency Stop Ground V8 Summary

generated_at=$(date -Is)
emergency_stop_ground_v8=${result}
killed_pid_count=${#KILLED_PIDS[@]}
killed_pids=${KILLED_PIDS[*]:-NONE}
remaining_suspicious_pid_count=${remaining_count}
remaining_suspicious_pids=$(printf '%s' "${remaining}" | tr '\n' ';' | sed 's/[[:space:]]\\+/ /g')
EOF
cat "${SUMMARY}"
