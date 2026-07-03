#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
RUN_DIR="${GROUND_EXPLORE_RUN_DIR:-${ROOT}/test-log/latest}"
MAIN_PID="${MAIN_PID:-}"
MODE="preclean"
while [ "$#" -gt 0 ]; do
  case "$1" in
    --run-dir) RUN_DIR="$2"; shift 2 ;;
    --main-pid) MAIN_PID="$2"; shift 2 ;;
    --mode) MODE="$2"; shift 2 ;;
    *) shift ;;
  esac
done
if [ -L "${RUN_DIR}" ]; then RUN_DIR="$(readlink -f "${RUN_DIR}")"; fi
mkdir -p "${RUN_DIR}/logs"

SUMMARY="${RUN_DIR}/self_safe_preclean_v8_5_summary.md"
KILLED_CSV="${RUN_DIR}/self_safe_preclean_v8_5_killed_pids.csv"
REMAINING_TXT="${RUN_DIR}/self_safe_preclean_v8_5_remaining_pids.txt"
SELF_PID="$$"
SELF_PPID="${PPID:-0}"
SELF_PGID="$(ps -o pgid= -p "${SELF_PID}" 2>/dev/null | tr -d ' ' || true)"
EXCLUDE_LIST="${SELF_SAFE_EXCLUDE_PID_LIST:-}"
[ -r "${RUN_DIR}/v8_5_exclude_pids.txt" ] && EXCLUDE_LIST="${EXCLUDE_LIST} $(tr '\n' ' ' <"${RUN_DIR}/v8_5_exclude_pids.txt")"
EXCLUDE_LIST="${EXCLUDE_LIST} ${SELF_PID} ${SELF_PPID} ${MAIN_PID:-}"

echo "[V8.5][PRECLEAN] START pid=${SELF_PID} main_pid=${MAIN_PID:-NONE} mode=${MODE}"
echo "pid,signal,reason,command" >"${KILLED_CSV}"
: >"${REMAINING_TXT}"

killed_pid_count=0
skipped_self_protection_count=0
declare -a TERMED_PIDS=()

is_number() { [[ "${1:-}" =~ ^[0-9]+$ ]]; }
pid_in_excludes() {
  local pid="$1" e
  for e in ${EXCLUDE_LIST}; do
    [ "${pid}" = "${e}" ] && return 0
  done
  return 1
}
cmd_for_pid() { ps -p "$1" -o command= 2>/dev/null || true; }
comm_for_pid() { ps -p "$1" -o comm= 2>/dev/null | tr -d ' ' || true; }
safe_kill_pid() {
  local pid="$1" reason="$2" signal="${3:-TERM}" cmd comm
  is_number "${pid}" || return 0
  [ "${pid}" = "${SELF_PID}" ] && { skipped_self_protection_count=$((skipped_self_protection_count + 1)); return 0; }
  [ -n "${MAIN_PID:-}" ] && [ "${pid}" = "${MAIN_PID}" ] && { skipped_self_protection_count=$((skipped_self_protection_count + 1)); return 0; }
  [ "${pid}" = "${SELF_PPID}" ] && { skipped_self_protection_count=$((skipped_self_protection_count + 1)); return 0; }
  pid_in_excludes "${pid}" && { skipped_self_protection_count=$((skipped_self_protection_count + 1)); return 0; }
  cmd="$(cmd_for_pid "${pid}")"
  [ -n "${cmd}" ] || return 0
  comm="$(comm_for_pid "${pid}")"
  case "${cmd}" in
    *host_run_source_safe_visual_nav2_explore_v8_5.sh*|*self_safe_preclean_ground_v8_5.sh*|*emergency_stop_ground_v8_5.sh*|*audit_env_source_early_exit_v8_5.sh*|*source_safe_env_setup_v8_5.sh*|*export_source_safe_visual_nav2_explore_v8_5_package.sh*) skipped_self_protection_count=$((skipped_self_protection_count + 1)); return 0 ;;
    *"${RUN_DIR}"*) skipped_self_protection_count=$((skipped_self_protection_count + 1)); return 0 ;;
    *codex*|*Codex*|*chatgpt*|*ChatGPT*|*ssh*|*sshd*|*gnome-terminal*|*konsole*|*xterm*|*terminator*|*tmux*|*screen*) skipped_self_protection_count=$((skipped_self_protection_count + 1)); return 0 ;;
  esac
  case "${comm}" in
    bash|sh|zsh)
      case "${cmd}" in
        *host_run_bounded_physics_first_visual_explore_v8.sh*|*host_run_stable_lock_rviz_nav2_explore_v8_1.sh*|*host_run_slam_gate_fix_nav2_manual_explore_v8_2.sh*|*host_run_no_silent_exit_visual_nav2_explore_v8_3.sh*|*run_explore_lite_nav2_v8_2.sh*|*run_explore_lite_nav2_v8_3.sh*) ;;
        *) skipped_self_protection_count=$((skipped_self_protection_count + 1)); return 0 ;;
      esac
      ;;
  esac
  if kill -"${signal}" "${pid}" >/dev/null 2>&1; then
    printf '%s,%s,%s,"%s"\n' "${pid}" "${signal}" "${reason}" "${cmd//\"/\"\"}" >>"${KILLED_CSV}"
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
      /send_short_nav2_goal_v8_[123]\.py/ ||
      /run_explore_lite_nav2_v8_[23]\.sh/ ||
      /spawn_entity\.py/ {print $1}'
  } | awk 'NF && !seen[$1]++ {print $1}'
}

for round in 1 2 3; do
  candidates="$(collect_candidates)"
  echo "[V8.5][PRECLEAN] round=${round} candidates=$(printf '%s' "${candidates}" | tr '\n' ' ')"
  while read -r pid; do
    [ -n "${pid}" ] || continue
    safe_kill_pid "${pid}" "preclean_round_${round}" TERM
  done <<<"${candidates}"
  sleep 1
  for pid in "${TERMED_PIDS[@]:-}"; do
    if kill -0 "${pid}" >/dev/null 2>&1; then
      safe_kill_pid "${pid}" "preclean_round_${round}_still_alive" KILL
    fi
  done
done

remaining="$(collect_candidates | while read -r pid; do
  [ -n "${pid}" ] || continue
  cmd="$(cmd_for_pid "${pid}")"
  [ -n "${cmd}" ] || continue
  printf '%s %s\n' "${pid}" "${cmd}"
done)"
printf '%s\n' "${remaining}" >"${REMAINING_TXT}"
remaining_suspicious_pid_count="$(printf '%s\n' "${remaining}" | awk 'NF{c++} END{print c+0}')"
preclean_status=PASS
[ "${remaining_suspicious_pid_count}" -gt 0 ] && preclean_status=PARTIAL
[ "${skipped_self_protection_count}" -gt 0 ] && [ "${preclean_status}" = "PASS" ] && preclean_status=PARTIAL

cat >"${SUMMARY}" <<EOF
# Self Safe Preclean V8.5

generated_at=$(date -Is)
mode=${MODE}
self_pid=${SELF_PID}
main_pid=${MAIN_PID:-NONE}
self_ppid=${SELF_PPID}
self_pgid=${SELF_PGID:-UNKNOWN}
preclean_status=${preclean_status}
self_safe_preclean=${preclean_status}
killed_pid_count=${killed_pid_count}
skipped_self_protection_count=${skipped_self_protection_count}
remaining_suspicious_pid_count=${remaining_suspicious_pid_count}
killed_pids_csv=${KILLED_CSV}
remaining_pids=${REMAINING_TXT}
preclean_killed_self=NO
kill_process_group_used=NO
dangerous_pkill_used=NO
EOF
cat "${SUMMARY}"
echo "[V8.5][PRECLEAN] ${preclean_status} killed_pid_count=${killed_pid_count} remaining_suspicious_pid_count=${remaining_suspicious_pid_count}"
exit 0
