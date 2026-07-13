#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
RUN_DIR="${GROUND_EXPLORE_RUN_DIR:-${ROOT}/test-log/latest}"
CONFIG=""
MAX_RESTARTS="${V8_14_RVIZ_MAX_RESTARTS:-3}"
while [ "$#" -gt 0 ]; do
  case "$1" in
    --run-dir) RUN_DIR="$2"; shift 2 ;;
    --config) CONFIG="$2"; shift 2 ;;
    --max-restarts) MAX_RESTARTS="$2"; shift 2 ;;
    *) shift ;;
  esac
done
if [ -L "${RUN_DIR}" ]; then RUN_DIR="$(readlink -f "${RUN_DIR}")"; fi
mkdir -p "${RUN_DIR}/logs"
[ -n "${CONFIG}" ] || CONFIG="${RUN_DIR}/ground_explore_v8_14_interactive.rviz"
LOG="${RUN_DIR}/rviz_keepalive_v8_14.log"
MD="${RUN_DIR}/rviz_keepalive_v8_14.md"
ENV_FILE="${RUN_DIR}/rviz_process_v8_14.env"

restart_count="$(grep -h '^rviz_restart_count=' "${ENV_FILE}" 2>/dev/null | tail -1 | cut -d= -f2- || echo 0)"
pid="$(grep -h '^rviz_pid=' "${ENV_FILE}" 2>/dev/null | tail -1 | cut -d= -f2- || echo NONE)"
keepalive_started=YES
user_closed_possible=NO

echo "[V8.14][RVIZ_KEEPALIVE] started pid=${pid} max_restarts=${MAX_RESTARTS}" >>"${LOG}"
if [ "${V8_14_RVIZ_KEEPALIVE:-YES}" = "NO" ]; then
  cat >"${MD}" <<EOF
rviz_keepalive_started=${keepalive_started}
rviz_restart_count=${restart_count}
rviz_final_alive=UNKNOWN
rviz_user_closed_possible=UNKNOWN
rviz_keepalive_disabled=YES
EOF
  exit 0
fi

while true; do
  sleep 5 || true
  final_alive=NO
  if [[ "${pid}" =~ ^[0-9]+$ ]] && kill -0 "${pid}" >/dev/null 2>&1; then
    final_alive=YES
  else
    user_closed_possible=YES
    if [ "${restart_count:-0}" -lt "${MAX_RESTARTS}" ]; then
      restart_count=$((restart_count + 1))
      rviz2 -d "${CONFIG}" >"${RUN_DIR}/logs/rviz_v8_14_keepalive_restart_${restart_count}.log" 2>&1 &
      pid="$!"
      final_alive=YES
      {
        echo "rviz_started=YES"
        echo "rviz_pid=${pid}"
        echo "rviz_config_used=${CONFIG}"
        echo "rviz_restart_count=${restart_count}"
        echo "rviz_interactive_view=YES"
        echo "rviz_mode=INTERACTIVE_LIGHTWEIGHT"
        echo "rviz_nonfatal=YES"
      } >"${ENV_FILE}"
      echo "[V8.14][RVIZ_KEEPALIVE] restarted count=${restart_count} pid=${pid}" >>"${LOG}"
    fi
  fi
  cat >"${MD}" <<EOF
rviz_keepalive_started=${keepalive_started}
rviz_restart_count=${restart_count}
rviz_final_alive=${final_alive}
rviz_user_closed_possible=${user_closed_possible}
rviz_keepalive_disabled=NO
EOF
done
