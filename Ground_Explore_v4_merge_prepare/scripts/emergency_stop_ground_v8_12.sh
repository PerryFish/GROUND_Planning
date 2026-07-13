#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LATEST="${ROOT}/test-log/latest"
RUN_DIR="${GROUND_EXPLORE_RUN_DIR:-${LATEST}}"
MAIN_PID="${MAIN_PID:-}"
MODE="standalone"
while [ "$#" -gt 0 ]; do
  case "$1" in
    --run-dir) RUN_DIR="$2"; shift 2 ;;
    --main-pid) MAIN_PID="$2"; shift 2 ;;
    --mode) MODE="$2"; shift 2 ;;
    *) shift ;;
  esac
done
if [ -L "${RUN_DIR}" ]; then RUN_DIR="$(readlink -f "${RUN_DIR}")"; fi
mkdir -p "${RUN_DIR}/logs" "${ROOT}/test-log"
[ -e "${LATEST}" ] || ln -s "${RUN_DIR}" "${LATEST}" 2>/dev/null || true
SUMMARY="${RUN_DIR}/emergency_stop_ground_v8_12_summary.md"
SELF_PID="$$"
SELF_PPID="${PPID:-0}"
EXCLUDE_LIST="${SELF_SAFE_EXCLUDE_PID_LIST:-}"
[ -r "${RUN_DIR}/v8_12_exclude_pids.txt" ] && EXCLUDE_LIST="${EXCLUDE_LIST} $(tr '\n' ' ' <"${RUN_DIR}/v8_12_exclude_pids.txt")"
[ "${MODE}" = "internal" ] && EXCLUDE_LIST="${EXCLUDE_LIST} ${SELF_PID} ${SELF_PPID} ${MAIN_PID:-}"

killed_pid_count=0
skipped_self_pid_count=0
declare -a TERMED_PIDS=()

is_number() { [[ "${1:-}" =~ ^[0-9]+$ ]]; }
pid_in_excludes() { local p="$1" e; for e in ${EXCLUDE_LIST}; do [ "${p}" = "${e}" ] && return 0; done; return 1; }
cmd_for_pid() { ps -p "$1" -o command= 2>/dev/null || true; }
comm_for_pid() { ps -p "$1" -o comm= 2>/dev/null | tr -d ' ' || true; }
safe_kill_pid() {
  local pid="$1" reason="$2" signal="${3:-TERM}" cmd comm
  is_number "${pid}" || return 0
  [ "${pid}" = "${SELF_PID}" ] && { skipped_self_pid_count=$((skipped_self_pid_count + 1)); return 0; }
  if [ "${MODE}" = "internal" ]; then
    [ -n "${MAIN_PID:-}" ] && [ "${pid}" = "${MAIN_PID}" ] && { skipped_self_pid_count=$((skipped_self_pid_count + 1)); return 0; }
    [ "${pid}" = "${SELF_PPID}" ] && { skipped_self_pid_count=$((skipped_self_pid_count + 1)); return 0; }
    pid_in_excludes "${pid}" && { skipped_self_pid_count=$((skipped_self_pid_count + 1)); return 0; }
  fi
  cmd="$(cmd_for_pid "${pid}")"
  [ -n "${cmd}" ] || return 0
  comm="$(comm_for_pid "${pid}")"
  case "${cmd}" in
    *emergency_stop_ground_v8_12.sh*|*export_graph_quarantine_robust_gazebo_fast_explore_v8_12_package.sh*) skipped_self_pid_count=$((skipped_self_pid_count + 1)); return 0 ;;
    *codex*|*Codex*|*chatgpt*|*ChatGPT*|*ssh*|*sshd*|*gnome-terminal*|*konsole*|*xterm*|*terminator*|*tmux*|*screen*) skipped_self_pid_count=$((skipped_self_pid_count + 1)); return 0 ;;
  esac
  if [ "${MODE}" = "internal" ]; then
    case "${cmd}" in *host_run_graph_quarantine_robust_gazebo_fast_explore_v8_12.sh*|*host_run_visual_planning_explore_v8_12.sh*) skipped_self_pid_count=$((skipped_self_pid_count + 1)); return 0 ;; esac
  fi
  case "${comm}" in
    bash|sh|zsh)
      case "${cmd}" in
        *host_run_bounded_physics_first_visual_explore_v8.sh*|*host_run_stable_lock_rviz_nav2_explore_v8_1.sh*|*host_run_slam_gate_fix_nav2_manual_explore_v8_2.sh*|*host_run_no_silent_exit_visual_nav2_explore_v8_3.sh*|*host_run_graph_quarantine_robust_gazebo_fast_explore_v8_12.sh*|*host_run_visual_planning_explore_v8_12.sh*|*run_explore_lite_nav2_v8_12.sh*|*run_explore_lite_nav2_v8_3.sh*|*run_explore_lite_nav2_v8_2.sh*) ;;
        *) skipped_self_pid_count=$((skipped_self_pid_count + 1)); return 0 ;;
      esac
      ;;
  esac
  if kill -"${signal}" "${pid}" >/dev/null 2>&1; then
    if [ "${signal}" = "TERM" ]; then
      TERMED_PIDS+=("${pid}")
      killed_pid_count=$((killed_pid_count + 1))
    fi
  fi
}

collect_candidates() {
  {
    for name in gzserver gzclient gazebo rviz2 slam_toolbox nav2_container controller_server planner_server bt_navigator behavior_server lifecycle_manager robot_state_publisher explore_lite explore; do
      pgrep -x "${name}" 2>/dev/null || true
    done
    ps -eo pid=,args= 2>/dev/null | awk '
      /host_run_bounded_physics_first_visual_explore_v8\.sh/ ||
      /host_run_stable_lock_rviz_nav2_explore_v8_1\.sh/ ||
      /host_run_slam_gate_fix_nav2_manual_explore_v8_2\.sh/ ||
      /host_run_no_silent_exit_visual_nav2_explore_v8_3\.sh/ ||
      /host_run_graph_quarantine_robust_gazebo_fast_explore_v8_12\.sh/ ||
      /host_run_visual_planning_explore_v8_12\.sh/ ||
      /start_nav2_single_owner_v8_12\.sh/ ||
      /check_nav2_lifecycle_observe_only_v8_12\.py/ ||
      /recover_nav2_lifecycle_single_owner_v8_12\.sh/ ||
      /send_short_nav2_goal_v8_12\.py/ ||
      /run_explore_lite_nav2_v8_12\.sh/ ||
      /spawn_entity\.py/ {print $1}'
  } | awk 'NF && !seen[$1]++ {print $1}'
}

cmd_vel_zero_domains="158 188 189 190 191 192"
for d in ${cmd_vel_zero_domains}; do
  ROS_DOMAIN_ID="${d}" ROS_LOCALHOST_ONLY=1 timeout 4 ros2 topic pub --once /cmd_vel geometry_msgs/msg/Twist "{linear: {x: 0.0}, angular: {z: 0.0}}" >/dev/null 2>&1 || true
done

for round in 1 2 3; do
  candidates="$(collect_candidates)"
  while read -r pid; do
    [ -n "${pid}" ] || continue
    safe_kill_pid "${pid}" "emergency_round_${round}" TERM
  done <<<"${candidates}"
  sleep 1
  for pid in "${TERMED_PIDS[@]:-}"; do
    kill -0 "${pid}" >/dev/null 2>&1 && safe_kill_pid "${pid}" "emergency_round_${round}_still_alive" KILL
  done
done

remaining="$(collect_candidates | while read -r pid; do
  [ -n "${pid}" ] || continue
  cmd="$(cmd_for_pid "${pid}")"
  [ -n "${cmd}" ] || continue
  printf '%s %s\n' "${pid}" "${cmd}"
done)"
remaining_suspicious_pid_count="$(printf '%s\n' "${remaining}" | awk 'NF{c++} END{print c+0}')"
result=PASS
[ "${remaining_suspicious_pid_count}" -gt 0 ] && result=PARTIAL
cat >"${SUMMARY}" <<EOF
emergency_stop_ground_v8_12=${result}
mode=${MODE}
main_pid=${MAIN_PID:-NONE}
self_pid=${SELF_PID}
killed_pid_count=${killed_pid_count}
skipped_self_pid_count=${skipped_self_pid_count}
remaining_suspicious_pid_count=${remaining_suspicious_pid_count}
remaining_suspicious_pids=$(printf '%s' "${remaining}" | tr '\n' ';')
kill_process_group_used=NO
dangerous_pkill_used=NO
cmd_vel_zero_attempted=YES
cmd_vel_zero_domains=${cmd_vel_zero_domains}
ros_domain_id=${ROS_DOMAIN_ID:-UNKNOWN}
EOF
cat "${SUMMARY}"
exit 0
