#!/usr/bin/env bash
set -euo pipefail

ROOT=${ROOT:-/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping}
REPORT_DIR=${REPORT_DIR:-$(cat "$ROOT/reports/p13_host_online_runtime/LATEST_REPORT_PATH.txt" 2>/dev/null || true)}
PID_DIR=${PID_DIR:-$REPORT_DIR/pids}
LOG_DIR=${LOG_DIR:-$REPORT_DIR/logs}
mkdir -p "$LOG_DIR"
STOP_LOG="$LOG_DIR/p13_stop_owned.log"
: > "$STOP_LOG"

if [ -z "${REPORT_DIR:-}" ] || [ ! -d "$PID_DIR" ]; then
  echo "NO_P13_PID_DIR" | tee -a "$STOP_LOG"
  exit 0
fi

while IFS=, read -r pid started cmdfile; do
  [ "${pid:-pid}" = "pid" ] && continue
  [ -n "${pid:-}" ] || continue
  if ! kill -0 "$pid" 2>/dev/null; then
    echo "PID_NOT_RUNNING pid=$pid" | tee -a "$STOP_LOG"
    continue
  fi
  expected=$(cat "$cmdfile" 2>/dev/null || true)
  current=$(tr '\0' ' ' < "/proc/$pid/cmdline" 2>/dev/null || true)
  if [ -z "$current" ] || [ -z "$expected" ] || [[ "$current" != *"${expected:0:24}"* ]]; then
    echo "PID_COMMAND_MISMATCH_SKIP pid=$pid expected=$expected current=$current" | tee -a "$STOP_LOG"
    continue
  fi
  echo "SIGINT pid=$pid cmd=$current" | tee -a "$STOP_LOG"
  kill -INT "$pid" 2>/dev/null || true
done < "$PID_DIR/pid_manifest.csv"

sleep 5

while IFS=, read -r pid started cmdfile; do
  [ "${pid:-pid}" = "pid" ] && continue
  if kill -0 "$pid" 2>/dev/null; then
    echo "SIGTERM pid=$pid" | tee -a "$STOP_LOG"
    kill -TERM "$pid" 2>/dev/null || true
  fi
done < "$PID_DIR/pid_manifest.csv"
