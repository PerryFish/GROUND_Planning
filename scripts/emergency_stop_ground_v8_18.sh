#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LATEST="${ROOT}/test-log/latest"
RUN_DIR="${GROUND_EXPLORE_RUN_DIR:-${LATEST}}"
if [ -L "${RUN_DIR}" ]; then RUN_DIR="$(readlink -f "${RUN_DIR}")"; fi
mkdir -p "${RUN_DIR}" "${RUN_DIR}/logs" "${ROOT}/test-log"

SELF_PID="$$"
cmd_vel_zero_attempted=NO
rviz_keepalive_stopped=NO
rviz2_stopped=NO
gazebo_stopped=NO
nav2_stopped=NO
slam_stopped=NO
explore_stopped=NO

if bash "${ROOT}/scripts/stop_rviz_keepalive_v8_18.sh" --kill-rviz >"${RUN_DIR}/logs/stop_rviz_keepalive_from_emergency_v8_18.log" 2>&1; then
  rviz_keepalive_stopped=YES
else
  grep -q '^rviz_respawn_prevented=YES' "${ROOT}/reports/V8_18_STOP_RVIZ_KEEPALIVE_REPORT.md" 2>/dev/null && rviz_keepalive_stopped=YES
fi

is_number() { [[ "${1:-}" =~ ^[0-9]+$ ]]; }
pid_alive() { is_number "$1" && kill -0 "$1" >/dev/null 2>&1; }
cmd_for_pid() { ps -p "$1" -o command= 2>/dev/null || true; }
comm_for_pid() { ps -p "$1" -o comm= 2>/dev/null | tr -d ' ' || true; }

safe_kill_pid() {
  local pid="$1" cmd comm
  pid_alive "${pid}" || return 1
  [ "${pid}" = "${SELF_PID}" ] && return 1
  cmd="$(cmd_for_pid "${pid}")"
  comm="$(comm_for_pid "${pid}")"
  case "${cmd}" in
    *emergency_stop_ground_v8_18.sh*|*stop_rviz_keepalive_v8_18.sh*) return 1 ;;
    *codex*|*Codex*|*chatgpt*|*ChatGPT*|*ssh*|*sshd*|*gnome-terminal*|*konsole*|*xterm*|*terminator*|*tmux*|*screen*) return 1 ;;
  esac
  case "${comm}" in
    gzserver|gzclient|rviz2|slam_toolbox|robot_state_publisher|controller_server|planner_server|bt_navigator|behavior_server|waypoint_follower|velocity_smoother|smoother_server|lifecycle_manager|nav2_container) ;;
    python3|python)
      case "${cmd}" in *explore*|*spawn_entity.py*|*nav2*|*slam_toolbox*) ;; *) return 1 ;; esac
      ;;
    explore|explore_lite) ;;
    bash|sh)
      case "${cmd}" in *run_explore_lite_nav2_v8_14.sh*|*start_nav2_background_v8_9.sh*) ;; *) return 1 ;; esac
      ;;
    *) return 1 ;;
  esac
  kill -TERM "${pid}" >/dev/null 2>&1 || true
  return 0
}

collect_candidates() {
  {
    for name in gzserver gzclient rviz2 slam_toolbox robot_state_publisher controller_server planner_server bt_navigator behavior_server waypoint_follower velocity_smoother smoother_server lifecycle_manager nav2_container explore explore_lite; do
      pgrep -x "${name}" 2>/dev/null || true
    done
    ps -eo pid=,args= 2>/dev/null | awk '
      /run_explore_lite_nav2_v8_14\.sh/ ||
      /start_nav2_background_v8_9\.sh/ ||
      /spawn_entity\.py/ ||
      /explore_lite/ {print $1}'
  } | awk 'NF && !seen[$1]++ {print $1}'
}

if command -v ros2 >/dev/null 2>&1; then
  for d in "${ROS_DOMAIN_ID:-}" 158 188 189 190 191 192; do
    [ -n "${d}" ] || continue
    ROS_DOMAIN_ID="${d}" timeout 3 ros2 topic pub --once /cmd_vel geometry_msgs/msg/Twist "{linear: {x: 0.0}, angular: {z: 0.0}}" >/dev/null 2>&1 || true
    cmd_vel_zero_attempted=YES
  done
fi

termed=""
for round in 1 2 3; do
  while IFS= read -r pid; do
    [ -n "${pid}" ] || continue
    if safe_kill_pid "${pid}"; then termed="${termed}${pid} "; fi
  done < <(collect_candidates)
  sleep 1
done
for pid in ${termed:-}; do
  pid_alive "${pid}" && kill -KILL "${pid}" >/dev/null 2>&1 || true
done

remaining="$(collect_candidates | while read -r pid; do
  [ -n "${pid}" ] || continue
  cmd="$(cmd_for_pid "${pid}")"
  [ -n "${cmd}" ] && printf '%s %s\n' "${pid}" "${cmd}"
done)"

pgrep -x rviz2 >/dev/null 2>&1 || rviz2_stopped=YES
if ! pgrep -x gzserver >/dev/null 2>&1 && ! pgrep -x gzclient >/dev/null 2>&1; then gazebo_stopped=YES; fi
if ! pgrep -x slam_toolbox >/dev/null 2>&1; then slam_stopped=YES; fi
if ! pgrep -x controller_server >/dev/null 2>&1 && ! pgrep -x planner_server >/dev/null 2>&1 && ! pgrep -x bt_navigator >/dev/null 2>&1 && ! pgrep -x nav2_container >/dev/null 2>&1; then nav2_stopped=YES; fi
if ! ps -eo args= 2>/dev/null | grep -E 'explore_lite|run_explore_lite_nav2_v8_14\.sh' | grep -v grep >/dev/null 2>&1; then explore_stopped=YES; fi

final_status=PASS
for v in "${rviz_keepalive_stopped}" "${rviz2_stopped}" "${gazebo_stopped}" "${nav2_stopped}" "${slam_stopped}" "${explore_stopped}"; do
  [ "${v}" = "YES" ] || final_status=PARTIAL
done

SUMMARY="${RUN_DIR}/emergency_stop_ground_v8_18_summary.md"
cat >"${SUMMARY}" <<EOF
GROUND_EXPLORE_V4_V8_18_EMERGENCY_STOP_SUMMARY
root=${ROOT}
rviz_keepalive_stopped=${rviz_keepalive_stopped}
rviz2_stopped=${rviz2_stopped}
gazebo_stopped=${gazebo_stopped}
nav2_stopped=${nav2_stopped}
slam_stopped=${slam_stopped}
explore_stopped=${explore_stopped}
cmd_vel_zero_attempted=${cmd_vel_zero_attempted}
dangerous_pkill_used=NO
process_group_kill_used=NO
final_status=${final_status}
EOF
cat "${SUMMARY}"
exit 0
