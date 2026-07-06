#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LATEST="${ROOT}/test-log/latest"
KILL_RVIZ=YES
while [ "$#" -gt 0 ]; do
  case "$1" in
    --kill-rviz) KILL_RVIZ=YES; shift ;;
    --keep-rviz) KILL_RVIZ=NO; shift ;;
    *) shift ;;
  esac
done

mkdir -p "${ROOT}/reports" "${ROOT}/test-log"

is_number() { [[ "${1:-}" =~ ^[0-9]+$ ]]; }
resolve_dir() {
  local d="$1"
  [ -n "${d}" ] || return 1
  [ -e "${d}" ] || return 1
  if [ -L "${d}" ]; then readlink -f "${d}" 2>/dev/null || return 1; else printf '%s\n' "${d}"; fi
}
append_unique() {
  local item="$1"
  [ -n "${item}" ] || return 0
  case ";${RUN_DIRS_JOINED:-};" in *";${item};"*) return 0 ;; esac
  RUN_DIRS+=("${item}")
  RUN_DIRS_JOINED="${RUN_DIRS_JOINED:-};${item}"
}

declare -a RUN_DIRS=()
RUN_DIRS_JOINED=""
latest_resolved="$(resolve_dir "${LATEST}" 2>/dev/null || true)"
[ -n "${latest_resolved}" ] && append_unique "${latest_resolved}"

while IFS= read -r d; do
  [ -n "${d}" ] && append_unique "${d}"
done < <(find "${ROOT}/test-log" -maxdepth 1 -type d -name '*persistent_interactive_rviz_return_home_v8_14*' -printf '%T@ %p\n' 2>/dev/null | sort -nr | awk 'NR<=5{print $2}')

while IFS= read -r f; do
  [ -n "${f}" ] || continue
  append_unique "$(dirname "${f}")"
done < <(find "${ROOT}/test-log" -maxdepth 3 -type f \( -name 'rviz_process_v8_14.env' -o -name 'rviz_keepalive_pid_v8_14_1.env' -o -name 'stage_status_v8_14.env' \) 2>/dev/null | sort -r | head -n 20)

[ "${#RUN_DIRS[@]}" -gt 0 ] || append_unique "${ROOT}/test-log"

shutdown_flag_written=NO
rviz_keepalive_stop_flag_written=NO
for d in "${RUN_DIRS[@]}"; do
  mkdir -p "${d}" 2>/dev/null || true
  for f in shutdown_requested_v8_18.flag shutdown_requested_v8_14_1.flag; do
    if printf 'requested_at=%s\nroot=%s\n' "$(date -Is)" "${ROOT}" >"${d}/${f}" 2>/dev/null; then
      shutdown_flag_written=YES
    fi
  done
  for f in rviz_keepalive_stop_v8_18.flag rviz_keepalive_stop_v8_14.flag rviz_keepalive_stop_v8_14_1.flag; do
    if printf 'requested_at=%s\nroot=%s\n' "$(date -Is)" "${ROOT}" >"${d}/${f}" 2>/dev/null; then
      rviz_keepalive_stop_flag_written=YES
    fi
  done
done

pid_alive() { is_number "$1" && kill -0 "$1" >/dev/null 2>&1; }
cmd_for_pid() { ps -p "$1" -o command= 2>/dev/null || true; }
comm_for_pid() { ps -p "$1" -o comm= 2>/dev/null | tr -d ' ' || true; }

collect_keepalive_pids() {
  {
    pgrep -af 'monitor_rviz_keepalive_v8_(14|14_1|17|18)\.sh' 2>/dev/null || true
    for d in "${RUN_DIRS[@]}"; do
      for f in "${d}/rviz_keepalive_pid_v8_14_1.env" "${d}/rviz_keepalive_pid_v8_18.env"; do
        [ -r "${f}" ] || continue
        grep -E '^(rviz_keepalive_pid|keepalive_pid)=' "${f}" 2>/dev/null | cut -d= -f2- || true
      done
    done
  } | awk '
    /^[0-9]+[[:space:]]/ {print $1; next}
    /^[0-9]+$/ {print $1}
  ' | awk 'NF && !seen[$1]++ {print $1}'
}

safe_kill_keepalive() {
  local pid="$1" cmd
  pid_alive "${pid}" || return 1
  cmd="$(cmd_for_pid "${pid}")"
  case "${cmd}" in
    *monitor_rviz_keepalive_v8_14.sh*|*monitor_rviz_keepalive_v8_14_1.sh*|*monitor_rviz_keepalive_v8_17.sh*|*monitor_rviz_keepalive_v8_18.sh*) ;;
    *) return 1 ;;
  esac
  kill -TERM "${pid}" >/dev/null 2>&1 || true
  sleep 0.5
  pid_alive "${pid}" && kill -KILL "${pid}" >/dev/null 2>&1 || true
  return 0
}

safe_kill_rviz2() {
  local pid="$1" comm cmd
  pid_alive "${pid}" || return 1
  comm="$(comm_for_pid "${pid}")"
  cmd="$(cmd_for_pid "${pid}")"
  [ "${comm}" = "rviz2" ] || case "${cmd}" in *"/rviz2"*|*" rviz2 "*) ;; *) return 1 ;; esac
  kill -TERM "${pid}" >/dev/null 2>&1 || true
  sleep 0.5
  pid_alive "${pid}" && kill -KILL "${pid}" >/dev/null 2>&1 || true
  return 0
}

keepalive_pids_found="$(collect_keepalive_pids | tr '\n' ' ' | sed 's/[[:space:]]*$//')"
keepalive_pids_killed=""
for pid in ${keepalive_pids_found:-}; do
  if safe_kill_keepalive "${pid}"; then
    keepalive_pids_killed="${keepalive_pids_killed}${pid} "
  fi
done
keepalive_pids_killed="$(printf '%s' "${keepalive_pids_killed:-NONE}" | sed 's/[[:space:]]*$//')"
[ -n "${keepalive_pids_found}" ] || keepalive_pids_found=NONE
[ -n "${keepalive_pids_killed}" ] || keepalive_pids_killed=NONE

rviz2_pids_found="NONE"
rviz2_pids_killed="NONE"
if [ "${KILL_RVIZ}" = "YES" ]; then
  rviz2_pids_found="$(pgrep -x rviz2 2>/dev/null | tr '\n' ' ' | sed 's/[[:space:]]*$//')"
  [ -n "${rviz2_pids_found}" ] || rviz2_pids_found=NONE
  killed=""
  for pid in ${rviz2_pids_found}; do
    if safe_kill_rviz2 "${pid}"; then killed="${killed}${pid} "; fi
  done
  rviz2_pids_killed="$(printf '%s' "${killed:-NONE}" | sed 's/[[:space:]]*$//')"
  [ -n "${rviz2_pids_killed}" ] || rviz2_pids_killed=NONE
else
  rviz2_pids_found="$(pgrep -x rviz2 2>/dev/null | tr '\n' ' ' | sed 's/[[:space:]]*$//')"
  [ -n "${rviz2_pids_found}" ] || rviz2_pids_found=NONE
fi

remaining_keepalive="$(collect_keepalive_pids | tr '\n' ' ' | sed 's/[[:space:]]*$//')"
rviz_respawn_prevented=NO
[ -z "${remaining_keepalive}" ] && rviz_respawn_prevented=YES

final_status=PASS
[ "${shutdown_flag_written}" = "YES" ] || final_status=PARTIAL
[ "${rviz_keepalive_stop_flag_written}" = "YES" ] || final_status=PARTIAL
[ "${rviz_respawn_prevented}" = "YES" ] || final_status=PARTIAL

REPORT="${ROOT}/reports/V8_18_STOP_RVIZ_KEEPALIVE_REPORT.md"
latest_now="$(resolve_dir "${LATEST}" 2>/dev/null || true)"
[ -n "${latest_now}" ] || latest_now="${ROOT}/test-log"
mkdir -p "${latest_now}" 2>/dev/null || true
LATEST_REPORT="${latest_now}/V8_18_STOP_RVIZ_KEEPALIVE_REPORT.md"
cat >"${REPORT}" <<EOF
GROUND_EXPLORE_V4_V8_18_STOP_RVIZ_KEEPALIVE_REPORT
root=${ROOT}
shutdown_flag_written=${shutdown_flag_written}
rviz_keepalive_stop_flag_written=${rviz_keepalive_stop_flag_written}
keepalive_pids_found=${keepalive_pids_found}
keepalive_pids_killed=${keepalive_pids_killed}
rviz2_pids_found=${rviz2_pids_found}
rviz2_pids_killed=${rviz2_pids_killed}
kill_rviz=${KILL_RVIZ}
rviz_respawn_prevented=${rviz_respawn_prevented}
final_status=${final_status}
EOF
cp -a "${REPORT}" "${LATEST_REPORT}" 2>/dev/null || true
cat "${REPORT}"
[ "${final_status}" = "PASS" ] && exit 0 || exit 2
