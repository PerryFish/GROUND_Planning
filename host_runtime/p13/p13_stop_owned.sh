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

tmp_order="$PID_DIR/stop_order.csv"
python3 - "$PID_DIR/pid_manifest.csv" "$tmp_order" <<'PY'
import csv, sys
priority = [
    "explore_lite", "explore_guard", "planner_client", "p13_nav2_online_goal_client",
    "planner_server", "bag_play", "evidence_recorder", "p12_projector",
    "ground_tf_bridge", "cmd_vel_monitor",
]
def score(row):
    cmdfile = row[2] if len(row) > 2 else ""
    text = open(cmdfile).read() if cmdfile else ""
    for i, key in enumerate(priority):
        if key in cmdfile or key in text:
            return i
    return len(priority)
rows=[]
with open(sys.argv[1], newline="") as f:
    for row in csv.reader(f):
        if row and row[0] != "pid":
            rows.append(row)
rows.sort(key=score)
with open(sys.argv[2], "w", newline="") as f:
    w=csv.writer(f); w.writerow(["pid","started","cmdfile"]); w.writerows(rows)
PY

clean_sigint_exit_count=0
sigterm_required_count=0
stale_pid_count=0

while IFS=, read -r pid started cmdfile; do
  [ "${pid:-pid}" = "pid" ] && continue
  [ -n "${pid:-}" ] || continue
  if ! kill -0 "$pid" 2>/dev/null; then
    echo "PID_NOT_RUNNING pid=$pid" | tee -a "$STOP_LOG"
    stale_pid_count=$((stale_pid_count + 1))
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
  for _ in $(seq 1 20); do
    if ! kill -0 "$pid" 2>/dev/null; then
      clean_sigint_exit_count=$((clean_sigint_exit_count + 1))
      break
    fi
    sleep 0.5
  done
done < "$tmp_order"

while IFS=, read -r pid started cmdfile; do
  [ "${pid:-pid}" = "pid" ] && continue
  if kill -0 "$pid" 2>/dev/null; then
    echo "SIGTERM pid=$pid" | tee -a "$STOP_LOG"
    kill -TERM "$pid" 2>/dev/null || true
    sigterm_required_count=$((sigterm_required_count + 1))
  fi
done < "$tmp_order"

{
  echo "clean_sigint_exit_count=$clean_sigint_exit_count"
  echo "sigterm_required_count=$sigterm_required_count"
  echo "stale_pid_count=$stale_pid_count"
} | tee "$LOG_DIR/p13_stop_owned_metrics.env"
