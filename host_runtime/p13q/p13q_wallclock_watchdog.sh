#!/usr/bin/env bash
set -euo pipefail

main_pid=
timeout_sec=360
report_dir=
stage_file=
start_epoch=$(date +%s)
while [ "$#" -gt 0 ]; do
  case "$1" in
    --main-pid) main_pid=$2; shift 2 ;;
    --timeout-sec) timeout_sec=$2; shift 2 ;;
    --report-dir) report_dir=$2; shift 2 ;;
    --stage-file) stage_file=$2; shift 2 ;;
    --start-epoch) start_epoch=$2; shift 2 ;;
    *) printf 'WATCHDOG_UNKNOWN_ARGUMENT=%s\n' "$1" >&2; exit 2 ;;
  esac
done
if [ -z "$main_pid" ] || [ -z "$report_dir" ] || [ -z "$stage_file" ]; then
  printf 'WATCHDOG_REQUIRED_ARGUMENT_MISSING\n' >&2
  exit 2
fi

mkdir -p "$report_dir/evidence"
while kill -0 "$main_pid" 2>/dev/null; do
  now=$(date +%s)
  elapsed=$((now - start_epoch))
  printf 'watchdog_wall_elapsed_sec=%s\nwatchdog_main_alive=1\n' "$elapsed" > "$report_dir/evidence/watchdog_status.env"
  if [ "$elapsed" -ge "$timeout_sec" ]; then
    timeout 5s env ROS2CLI_DISABLE_DAEMON=1 ros2 node list > "$report_dir/evidence/watchdog_nodes.txt" 2>&1 || true
    timeout 5s env ROS2CLI_DISABLE_DAEMON=1 ros2 topic list -t > "$report_dir/evidence/watchdog_topics.txt" 2>&1 || true
    timeout 5s env ROS2CLI_DISABLE_DAEMON=1 ros2 action list -t > "$report_dir/evidence/watchdog_actions.txt" 2>&1 || true
    ps -eo pid,ppid,pgid,state,lstart,args > "$report_dir/evidence/watchdog_processes.txt"
    cp "$stage_file" "$report_dir/evidence/watchdog_stage_snapshot.env" 2>/dev/null || true
    printf 'failure_class=SMOKE_TOTAL_WALL_TIMEOUT\nwall_elapsed_sec=%s\nmain_pid=%s\n' "$elapsed" "$main_pid" \
      > "$report_dir/evidence/watchdog_timeout.env"
    kill -INT "$main_pid" 2>/dev/null || true
    for _ in $(seq 1 20); do
      kill -0 "$main_pid" 2>/dev/null || exit 0
      sleep 1
    done
    kill -TERM "$main_pid" 2>/dev/null || true
    exit 68
  fi
  sleep 5
done
