#!/usr/bin/env bash
set -euo pipefail

cmd=${1:-}
shift || true

start_ticks() {
  awk '{print $22}' "/proc/$1/stat" 2>/dev/null || true
}

cmdline() {
  tr '\0' ' ' < "/proc/$1/cmdline" 2>/dev/null || true
}

exe_path() {
  readlink -f "/proc/$1/exe" 2>/dev/null || true
}

env_domain() {
  tr '\0' '\n' < "/proc/$1/environ" 2>/dev/null | awk -F= '$1=="ROS_DOMAIN_ID"{print $2; exit}' || true
}

if [ "$cmd" = "start" ]; then
  role=$1; report_dir=$2; shift 2
  mkdir -p "$report_dir/pids" "$report_dir/logs"
  manifest="$report_dir/pids/process_manifest.tsv"
  [ -f "$manifest" ] || printf 'role\twrapper_pid\tchild_pid\tprocess_start_ticks\tparent_pid\tfull_cmdline\texecutable\treport_dir\tros_domain_id\n' > "$manifest"
  "$@" > "$report_dir/logs/${role}.log" 2>&1 &
  wrapper=$!
  sleep 0.4
  child=$(pgrep -P "$wrapper" | head -1 || true)
  pid=${child:-$wrapper}
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
    "$role" "$wrapper" "${child:-}" "$(start_ticks "$pid")" "$(awk '{print $4}' /proc/$pid/stat 2>/dev/null || true)" \
    "$(cmdline "$pid")" "$(exe_path "$pid")" "$report_dir" "${ROS_DOMAIN_ID:-}" >> "$manifest"
  echo "$wrapper"
  exit 0
fi

if [ "$cmd" = "stop" ]; then
  report_dir=$1
  manifest="$report_dir/pids/process_manifest.tsv"
  log="$report_dir/logs/p13c_process_stop.log"
  metrics="$report_dir/evidence/process_stop_metrics.env"
  mkdir -p "$report_dir/logs" "$report_dir/evidence"
  : > "$log"
  clean=0; term=0; stale=0; mismatch=0; unowned=0
  [ -f "$manifest" ] || { echo "NO_MANIFEST" | tee -a "$log"; exit 0; }
  order='explore_lite explore_goal_guard planner_client planner_server bag_play bag_record raytrace_projector planar_tf_bridge runtime_monitor cmd_vel_monitor fast_livo'
  tmp="$report_dir/pids/stop_order.tsv"
  python3 - "$manifest" "$tmp" "$order" <<'PY'
import csv, sys
order=sys.argv[3].split()
rank={name:i for i,name in enumerate(order)}
rows=[]
with open(sys.argv[1], newline='') as f:
    rd=csv.DictReader(f, delimiter='\t')
    for row in rd:
        rows.append(row)
rows.sort(key=lambda r: rank.get(r['role'], 999))
with open(sys.argv[2],'w',newline='') as f:
    wr=csv.DictWriter(f, fieldnames=rd.fieldnames, delimiter='\t')
    wr.writeheader(); wr.writerows(rows)
PY
  tail -n +2 "$tmp" | while IFS=$'\t' read -r role wrapper child ticks ppid full exe rdir domain; do
    pid=${child:-$wrapper}
    if ! kill -0 "$pid" 2>/dev/null; then
      echo "STALE role=$role pid=$pid" | tee -a "$log"; continue
    fi
    current_ticks=$(start_ticks "$pid")
    current_domain=$(env_domain "$pid")
    current_cmd=$(cmdline "$pid")
    if [ "$current_ticks" != "$ticks" ] || [ "$rdir" != "$report_dir" ] || [ "$current_domain" != "${ROS_DOMAIN_ID:-$domain}" ]; then
      echo "MISMATCH_SKIP role=$role pid=$pid" | tee -a "$log"; continue
    fi
    echo "SIGINT role=$role pid=$pid cmd=$current_cmd" | tee -a "$log"
    kill -INT "$pid" 2>/dev/null || true
    exited=0
    for _ in $(seq 1 20); do
      if ! kill -0 "$pid" 2>/dev/null; then exited=1; break; fi
      sleep 0.5
    done
    if [ "$exited" = "1" ]; then
      echo "CLEAN_EXIT role=$role pid=$pid" | tee -a "$log"
    else
      echo "SIGTERM role=$role pid=$pid" | tee -a "$log"
      kill -TERM "$pid" 2>/dev/null || true
    fi
  done
  clean=$(grep -c '^CLEAN_EXIT' "$log" || true)
  term=$(grep -c '^SIGTERM' "$log" || true)
  stale=$(grep -c '^STALE' "$log" || true)
  mismatch=$(grep -c '^MISMATCH' "$log" || true)
  {
    echo "clean_sigint_exit_count=$clean"
    echo "sigterm_required_count=$term"
    echo "stale_pid_count=$stale"
    echo "pid_command_mismatch_count=$mismatch"
    echo "unowned_process_killed_count=$unowned"
  } | tee "$metrics"
  exit 0
fi

echo "usage: $0 start ROLE REPORT_DIR -- command... | stop REPORT_DIR" >&2
exit 2
