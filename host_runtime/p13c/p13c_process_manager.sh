#!/usr/bin/env bash
set -euo pipefail

ROOT=${ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}
# shellcheck disable=SC1091
source "$ROOT/host_runtime/p13c/p13c_common.sh"

cmd=${1:-}
if [ "$#" -gt 0 ]; then
  shift
fi

manifest_header=$'role\twrapper_pid\tchild_pid\tprocess_start_ticks\tparent_pid\tfull_cmdline\texecutable\treport_dir\tros_domain_id'

start_ticks() {
  awk '{print $22}' "/proc/$1/stat" 2>/dev/null || true
}

parent_pid() {
  awk '{print $4}' "/proc/$1/stat" 2>/dev/null || true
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

process_group_id() {
  awk '{print $5}' "/proc/$1/stat" 2>/dev/null || true
}

process_state() {
  awk '{print $3}' "/proc/$1/stat" 2>/dev/null || true
}

pid_is_alive() {
  local pid=$1
  kill -0 "$pid" 2>/dev/null && [ "$(process_state "$pid")" != Z ]
}

snapshot_owned_chain() {
  local role=$1 report_dir=$2 wrapper=$3 leaf=$4 output pid depth=0 ppid
  output="$report_dir/pids/${role}_owned_chain.usv"
  : > "$output"
  pid=$leaf
  while :; do
    [ -r "/proc/$pid/stat" ] || return 1
    ppid=$(parent_pid "$pid")
    printf '%s\x1f%s\x1f%s\x1f%s\x1f%s\x1f%s\x1f%s\n' \
      "$depth" "$pid" "$ppid" "$(process_group_id "$pid")" \
      "$(start_ticks "$pid")" "$(cmdline "$pid")" "$(exe_path "$pid")" >> "$output"
    [ "$pid" = "$wrapper" ] && break
    [ -n "$ppid" ] && [ "$ppid" -gt 1 ] || return 1
    pid=$ppid
    depth=$((depth + 1))
    [ "$depth" -le 16 ] || return 1
  done
}

pid_identity_matches() {
  local pid=$1 ticks=$2 pgid=$3 expected_cmd=$4 expected_exe=$5
  pid_is_alive "$pid" &&
    [ "$(start_ticks "$pid")" = "$ticks" ] &&
    [ "$(process_group_id "$pid")" = "$pgid" ] &&
    [ "$(cmdline "$pid")" = "$expected_cmd" ] &&
    [ "$(exe_path "$pid")" = "$expected_exe" ]
}

chain_remaining_count() {
  local chain=$1 count=0 depth pid ppid pgid ticks expected_cmd expected_exe
  while IFS=$'\x1f' read -r depth pid ppid pgid ticks expected_cmd expected_exe; do
    pid_is_alive "$pid" && count=$((count + 1))
  done < "$chain"
  printf '%s\n' "$count"
}

chain_verified_remaining_count() {
  local chain=$1 count=0 depth pid ppid pgid ticks expected_cmd expected_exe
  while IFS=$'\x1f' read -r depth pid ppid pgid ticks expected_cmd expected_exe; do
    if pid_identity_matches "$pid" "$ticks" "$pgid" "$expected_cmd" "$expected_exe"; then
      count=$((count + 1))
    fi
  done < "$chain"
  printf '%s\n' "$count"
}

wait_chain_exit() {
  local chain=$1 timeout_sec=$2 attempts remaining
  attempts=$(awk -v seconds="$timeout_sec" 'BEGIN {print int(seconds * 5 + 0.5)}')
  [ "$attempts" -ge 1 ] || attempts=1
  for _ in $(seq 1 "$attempts"); do
    remaining=$(chain_remaining_count "$chain")
    [ "$remaining" -eq 0 ] && return 0
    sleep 0.2
  done
  return 1
}

signal_owned_chain() {
  local chain=$1 signal=$2 role=$3 report_dir=$4
  local depth pid ppid pgid ticks expected_cmd expected_exe
  while IFS=$'\x1f' read -r depth pid ppid pgid ticks expected_cmd expected_exe; do
    pid_is_alive "$pid" || continue
    if ! pid_identity_matches "$pid" "$ticks" "$pgid" "$expected_cmd" "$expected_exe"; then
      # A leaf signal can make its wrappers exit between the liveness and
      # identity reads. An already-gone PID is success, not an ownership fault.
      pid_is_alive "$pid" || continue
      log_error "IDENTITY_REVALIDATION_FAILED role=$role signal=$signal pid=$pid"
      return 1
    fi
    if [ "$role" = planner_server ] && [ "$depth" -eq 0 ]; then
      case "$expected_cmd" in
        *"--params-file $report_dir/config/"*) ;;
        *) log_error "PLANNER_PARAMS_OWNERSHIP_FAILED pid=$pid"; return 1 ;;
      esac
    fi
    log_line "SIGNAL role=$role signal=$signal pid=$pid depth=$depth pgid=$pgid"
    kill "-$signal" "$pid" 2>/dev/null || true
  done < "$chain"
}

deepest_child() {
  local current=$1 children next
  while children=$(pgrep -P "$current" 2>/dev/null); do
    next=$(printf '%s\n' "$children" | awk 'NR==1 {print; exit}')
    [ -n "$next" ] || break
    current=$next
  done
  printf '%s\n' "$current"
}

write_clean_metrics() {
  local metrics=$1 result=$2 clean=${3:-0} term=${4:-0} stale=${5:-0} mismatch=${6:-0} unowned=${7:-0}
  local kill_count=${8:-0} remaining=${9:-0} planner_int=${10:-0} planner_term=${11:-0}
  local planner_kill=${12:-0} planner_result=${13:-NOT_STARTED} manager_rc=${14:-0}
  local runtime_metrics="${metrics%/*}/runtime_process_metrics.env" unexpected=0 expected=0
  if [ -f "$runtime_metrics" ]; then
    unexpected=$(awk -F= '$1=="unexpected_early_exit_count" {print $2; exit}' "$runtime_metrics")
    expected=$(awk -F= '$1=="expected_natural_exit_count" {print $2; exit}' "$runtime_metrics")
  fi
  unexpected=${unexpected:-0}
  expected=${expected:-0}
  local content
  content=$(
    printf 'process_manager_result=%s\n' "$result"
    printf 'process_manager_return_code=%s\n' "$manager_rc"
    printf 'clean_sigint_exit_count=%s\n' "$clean"
    printf 'sigterm_required_count=%s\n' "$term"
    printf 'stale_pid_count=%s\n' "$stale"
    printf 'expected_natural_exit_count=%s\n' "$expected"
    printf 'unexpected_early_exit_count=%s\n' "$unexpected"
    printf 'cleanup_stale_manifest_entry_count=%s\n' "$stale"
    printf 'owned_process_clean_exit_count=%s\n' "$clean"
    printf 'pid_command_mismatch_count=%s\n' "$mismatch"
    printf 'unowned_process_skip_count=%s\n' "$unowned"
    printf 'unowned_process_killed_count=0\n'
    printf 'forced_sigkill_count=%s\n' "$kill_count"
    printf 'remaining_owned_process_count=%s\n' "$remaining"
    printf 'planner_sigint_required=%s\n' "$planner_int"
    printf 'planner_sigterm_required=%s\n' "$planner_term"
    printf 'planner_sigkill_required=%s\n' "$planner_kill"
    printf 'planner_shutdown_result=%s\n' "$planner_result"
    if [ "$remaining" -eq 0 ] && [[ "$planner_result" != FAILED_* ]] && [ "$planner_result" != ROS_GRAPH_GHOST_TIMEOUT ]; then
      printf 'environment_clean=YES\n'
    else
      printf 'environment_clean=NO\n'
    fi
    if [ "$planner_kill" -eq 1 ]; then printf 'functional_pass=NO\n'; else printf 'functional_pass=NOT_EVALUATED\n'; fi
  )
  printf '%s\n' "$content" > "$metrics"
  printf '%s\n' "$content"
}

log_line() {
  printf '%s\n' "$*" >> "$log"
  printf '%s\n' "$*"
}

log_error() {
  printf '%s\n' "$*" >> "$log"
  printf '%s\n' "$*" >&2
}

if [ "$cmd" = "start" ]; then
  if [ "$#" -lt 3 ]; then
    echo "PROCESS_MANAGER_START_ARGUMENTS_INVALID" >&2
    exit 2
  fi
  role=$1
  report_dir=$2
  shift 2
  mkdir -p "$report_dir/pids" "$report_dir/logs"
  manifest="$report_dir/pids/process_manifest.tsv"
  [ -f "$manifest" ] || printf '%s\n' "$manifest_header" > "$manifest"
  if [ "$(sed -n '1p' "$manifest")" != "$manifest_header" ]; then
    echo "MANIFEST_FORMAT_INVALID" >&2
    exit 4
  fi

  (
    if "$@" > "$report_dir/logs/${role}.log" 2>&1; then
      process_rc=0
    else
      process_rc=$?
    fi
    printf '%s\n' "$process_rc" > "$report_dir/logs/${role}.exit_code"
    exit "$process_rc"
  ) &
  wrapper=$!
  sleep 0.4
  if ! kill -0 "$wrapper" 2>/dev/null; then
    process_rc=UNKNOWN
    [ -s "$report_dir/logs/${role}.exit_code" ] && process_rc=$(<"$report_dir/logs/${role}.exit_code")
    echo "PROCESS_EXITED_IMMEDIATELY role=$role pid=$wrapper process_exit_code=$process_rc log_path=$report_dir/logs/${role}.log" >&2
    tail -n 50 "$report_dir/logs/${role}.log" >&2 || true
    exit 5
  fi
  child=$(deepest_child "$wrapper")
  [ "$child" = "$wrapper" ] && child=
  pid=${child:-$wrapper}
  ticks=$(start_ticks "$pid")
  full=$(cmdline "$pid")
  executable=$(exe_path "$pid")
  if [ -z "$ticks" ] || [ -z "$full" ] || [ -z "$executable" ]; then
    echo "PROCESS_OWNERSHIP_CAPTURE_FAILED role=$role pid=$pid" >&2
    kill -INT "$wrapper" 2>/dev/null || true
    exit 6
  fi
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
    "$role" "$wrapper" "$child" "$ticks" "$(parent_pid "$pid")" \
    "$full" "$executable" "$report_dir" "${ROS_DOMAIN_ID:-}" >> "$manifest"
  if ! snapshot_owned_chain "$role" "$report_dir" "$wrapper" "$pid"; then
    echo "PROCESS_CHAIN_CAPTURE_FAILED role=$role wrapper=$wrapper leaf=$pid" >&2
    kill -INT "$pid" 2>/dev/null || true
    kill -INT "$wrapper" 2>/dev/null || true
    exit 6
  fi
  echo "$wrapper"
  exit 0
fi

if [ "$cmd" = "stop" ]; then
  if [ "$#" -ne 1 ]; then
    echo "PROCESS_MANAGER_STOP_ARGUMENTS_INVALID" >&2
    exit 2
  fi
  report_dir=$1
  manifest="$report_dir/pids/process_manifest.tsv"
  log="$report_dir/logs/p13c_process_stop.log"
  metrics="$report_dir/evidence/process_stop_metrics.env"
  mkdir -p "$report_dir/logs" "$report_dir/evidence" "$report_dir/pids"
  : > "$log"

  if [ ! -f "$manifest" ]; then
    log_line "NO_MANIFEST_CLEAN_STATE"
    log_line "CLEANUP_NO_OWNED_PROCESS"
    write_clean_metrics "$metrics" CLEAN_NO_MANIFEST
    exit 0
  fi
  if [ ! -s "$manifest" ]; then
    log_line "EMPTY_MANIFEST_CLEAN_STATE"
    log_line "CLEANUP_NO_OWNED_PROCESS"
    write_clean_metrics "$metrics" CLEAN_EMPTY_MANIFEST
    exit 0
  fi
  if [ "$(sed -n '1p' "$manifest")" != "$manifest_header" ]; then
    log_error "MANIFEST_FORMAT_INVALID"
    printf 'process_manager_result=MANIFEST_FORMAT_INVALID\nprocess_manager_return_code=4\n' > "$metrics"
    exit 4
  fi
  if [ "$(awk 'END {print NR}' "$manifest")" -eq 1 ]; then
    log_line "HEADER_ONLY_MANIFEST_CLEAN_STATE"
    log_line "CLEANUP_NO_OWNED_PROCESS"
    write_clean_metrics "$metrics" CLEAN_HEADER_ONLY_MANIFEST
    exit 0
  fi

  order='rviz explore_lite explore_goal_guard planner_client planner_server bag_play bag_record raytrace_projector planar_tf_bridge runtime_monitor cmd_vel_monitor fast_livo'
  tmp="$report_dir/pids/stop_order.usv"
  if python3 - "$manifest" "$tmp" "$order" "$report_dir" <<'PY'
import csv
import sys

manifest, output, order_text, expected_report = sys.argv[1:]
order = order_text.split()
rank = {name: index for index, name in enumerate(order)}
required = [
    "role", "wrapper_pid", "child_pid", "process_start_ticks", "parent_pid",
    "full_cmdline", "executable", "report_dir", "ros_domain_id",
]
with open(manifest, newline="", encoding="utf-8") as stream:
    reader = csv.DictReader(stream, delimiter="\t")
    if reader.fieldnames != required:
        raise ValueError("unexpected manifest header")
    rows = list(reader)
for row in rows:
    if None in row or any("\t" in (value or "") for value in row.values()):
        raise ValueError("malformed TSV row")
    if not row["role"] or not row["wrapper_pid"].isdigit():
        raise ValueError("invalid role or wrapper pid")
    if row["child_pid"] and not row["child_pid"].isdigit():
        raise ValueError("invalid child pid")
    if not row["process_start_ticks"].isdigit() or not row["full_cmdline"] or not row["executable"]:
        raise ValueError("missing ownership field")
    if row["report_dir"] != expected_report:
        # A valid but unowned row is retained so the shell can report and skip it.
        pass
rows.sort(key=lambda row: rank.get(row["role"], 999))
with open(output, "w", encoding="utf-8", newline="") as stream:
    for row in rows:
        stream.write("\x1f".join(row[name] for name in required) + "\n")
PY
  then
    :
  else
    parser_rc=$?
    log_error "MANIFEST_FORMAT_INVALID parser_rc=$parser_rc"
    printf 'process_manager_result=MANIFEST_FORMAT_INVALID\nprocess_manager_return_code=4\n' > "$metrics"
    exit 4
  fi

  planner_int=0
  planner_term=0
  planner_kill=0
  planner_result=NOT_STARTED
  forced_kill=0
  remaining_owned=0
  cleanup_error=0
  graph_ghost_timeout=0
  while IFS=$'\x1f' read -r role wrapper child ticks ppid full executable rdir domain; do
    pid=${child:-$wrapper}
    if ! pid_is_alive "$pid"; then
      if [ "$role" = bag_play ] && [ -s "$report_dir/logs/${role}.exit_code" ] && \
         [ "$(<"$report_dir/logs/${role}.exit_code")" = 0 ]; then
        log_line "EXPECTED_NATURAL_EXIT role=$role pid=$pid result=COMPLETED"
        p13c_runtime_metrics="$report_dir/evidence/runtime_process_metrics.env"
        current_expected=$(awk -F= '$1=="expected_natural_exit_count" {print $2}' "$p13c_runtime_metrics" 2>/dev/null)
        current_expected=${current_expected:-0}
        awk -F= -v value="$((current_expected + 1))" '$1=="expected_natural_exit_count" {print "expected_natural_exit_count=" value; next} {print}' \
          "$p13c_runtime_metrics" > "$p13c_runtime_metrics.tmp.$$"
        mv "$p13c_runtime_metrics.tmp.$$" "$p13c_runtime_metrics"
        continue
      fi
      log_line "STALE role=$role pid=$pid"
      continue
    fi
    if [ "$rdir" != "$report_dir" ]; then
      log_line "UNOWNED_SKIP role=$role pid=$pid reason=report_dir"
      cleanup_error=1
      continue
    fi
    current_ticks=$(start_ticks "$pid")
    current_domain=$(env_domain "$pid")
    current_cmd=$(cmdline "$pid")
    current_executable=$(exe_path "$pid")
    if [ "$current_ticks" != "$ticks" ]; then
      log_line "MISMATCH_SKIP role=$role pid=$pid reason=start_time"
      cleanup_error=1
      continue
    fi
    if [ "$current_cmd" != "$full" ] || [ "$current_executable" != "$executable" ]; then
      log_line "MISMATCH_SKIP role=$role pid=$pid reason=command"
      cleanup_error=1
      continue
    fi
    if [ -n "$domain" ] && [ "$current_domain" != "$domain" ]; then
      log_line "UNOWNED_SKIP role=$role pid=$pid reason=ros_domain"
      cleanup_error=1
      continue
    fi
    chain="$report_dir/pids/${role}_owned_chain.usv"
    if [ ! -s "$chain" ]; then
      if ! snapshot_owned_chain "$role" "$report_dir" "$wrapper" "$pid"; then
        log_error "PROCESS_CHAIN_RECONSTRUCTION_FAILED role=$role leaf=$pid wrapper=$wrapper"
        cleanup_error=1
        continue
      fi
    fi
    if [ "$role" = planner_server ]; then
      planner_int=1
      lifecycle_rc=0
      timeout 5s env ROS2CLI_DISABLE_DAEMON=1 ros2 lifecycle set /p13c/planner_server shutdown \
        > "$report_dir/evidence/planner_lifecycle_shutdown.txt" 2>&1 || lifecycle_rc=$?
      printf 'lifecycle_shutdown_rc=%s\n' "$lifecycle_rc" > "$report_dir/evidence/planner_lifecycle_shutdown.env"
    fi
    if ! signal_owned_chain "$chain" INT "$role" "$report_dir"; then
      cleanup_error=1
      continue
    fi
    if wait_chain_exit "$chain" "${P13C_SIGINT_WAIT_SEC:-5}"; then
      log_line "CLEAN_EXIT role=$role signal=INT"
      [ "$role" = planner_server ] && planner_result=GRACEFUL_SIGINT
      continue
    fi
    [ "$role" = planner_server ] && planner_term=1
    if ! signal_owned_chain "$chain" TERM "$role" "$report_dir"; then
      cleanup_error=1
      continue
    fi
    if wait_chain_exit "$chain" "${P13C_SIGTERM_WAIT_SEC:-5}"; then
      log_line "CLEAN_EXIT role=$role signal=TERM"
      [ "$role" = planner_server ] && planner_result=ESCALATED_SIGTERM
      continue
    fi
    [ "$role" = planner_server ] && planner_kill=1
    if ! signal_owned_chain "$chain" KILL "$role" "$report_dir"; then
      cleanup_error=1
      continue
    fi
    forced_kill=$((forced_kill + 1))
    if wait_chain_exit "$chain" "${P13C_SIGKILL_WAIT_SEC:-3}"; then
      log_line "FORCED_EXIT role=$role signal=KILL"
      [ "$role" = planner_server ] && planner_result=FORCED_SIGKILL
    else
      role_remaining=$(chain_remaining_count "$chain")
      remaining_owned=$((remaining_owned + role_remaining))
      log_error "OWNED_PROCESS_REMAINS role=$role count=$role_remaining"
      [ "$role" = planner_server ] && planner_result=FAILED_PROCESS_REMAINS
      cleanup_error=1
    fi
  done < "$tmp"

  remaining_owned=0
  for chain_file in "$report_dir"/pids/*_owned_chain.usv; do
    [ -e "$chain_file" ] || continue
    chain_remaining=$(chain_verified_remaining_count "$chain_file")
    remaining_owned=$((remaining_owned + chain_remaining))
  done

  clean=$(grep -c '^CLEAN_EXIT' "$log" || true)
  term=$(grep -c ' signal=TERM ' "$log" || true)
  stale=$(grep -c '^STALE' "$log" || true)
  mismatch=$(grep -c '^MISMATCH' "$log" || true)
  unowned=$(grep -c '^UNOWNED' "$log" || true)
  if [ "$planner_int" -eq 1 ] && [ "$remaining_owned" -eq 0 ]; then
    graph_remaining=0
    graph_query_rc=0
    graph_start=$(date +%s)
    graph_timeout=${PLANNER_GRAPH_CONVERGENCE_TIMEOUT_SEC:-60}
    graph_poll=${PLANNER_GRAPH_POLL_INTERVAL_SEC:-2}
    timeline="$report_dir/evidence/planner_graph_cleanup_timeline.csv"
    printf 'wall_time,elapsed_sec,remaining_process_count,remaining_node_count,observed_nodes\n' > "$timeline"
    if ! p13c_safe_source_ros_environment "$ROOT"; then
      graph_query_rc=75
    fi
    while :; do
      graph_now=$(date +%s)
      graph_elapsed=$((graph_now - graph_start))
      if planner_nodes=$(timeout 3s env ROS2CLI_DISABLE_DAEMON=1 ros2 node list 2>&1); then
        graph_query_rc=0
      else
        graph_query_rc=$?
        planner_nodes=
      fi
      printf '%s\n' "$planner_nodes" > "$report_dir/evidence/planner_nodes_after_cleanup.txt"
      if [ "$graph_query_rc" -eq 0 ]; then
        graph_remaining=$(printf '%s\n' "$planner_nodes" | awk '/^\/p13c\/(planner_server|global_costmap\/global_costmap|transform_listener_impl_)/ {count++} END {print count+0}')
      fi
      observed=$(printf '%s\n' "$planner_nodes" | awk '/^\/p13c\/(planner_server|global_costmap\/global_costmap|transform_listener_impl_)/ {printf "%s%s", separator, $0; separator=";"}')
      printf '%s,%s,0,%s,"%s"\n' "$(date --iso-8601=ns)" "$graph_elapsed" "$graph_remaining" "$observed" >> "$timeline"
      [ "$graph_query_rc" -eq 0 ] && [ "$graph_remaining" -eq 0 ] && break
      if [ "$graph_elapsed" -ge "$graph_timeout" ]; then
        graph_ghost_timeout=1
        break
      fi
      sleep "$graph_poll"
    done
    printf 'graph_query_rc=%s\nremaining_planner_ros_node_count=%s\n' "$graph_query_rc" "$graph_remaining" \
      > "$report_dir/evidence/planner_graph_cleanup.env"
    if [ "$graph_ghost_timeout" -eq 1 ]; then
      planner_result=ROS_GRAPH_GHOST_TIMEOUT
    elif [ "$planner_kill" -eq 1 ]; then
      planner_result=CLEAN_FORCED_SIGKILL_GRAPH_CONVERGED
    fi
  fi
  manager_rc=0
  result=CLEAN_OWNED_PROCESSES
  if [ "$forced_kill" -gt 0 ]; then manager_rc=70; result=CLEAN_FORCED_SIGKILL; fi
  if [ "$cleanup_error" -ne 0 ]; then manager_rc=71; result=CLEANUP_INCOMPLETE; fi
  if [ "$graph_ghost_timeout" -ne 0 ]; then manager_rc=72; result=ROS_GRAPH_GHOST_TIMEOUT; fi
  write_clean_metrics "$metrics" "$result" "$clean" "$term" "$stale" "$mismatch" "$unowned" \
    "$forced_kill" "$remaining_owned" "$planner_int" "$planner_term" "$planner_kill" "$planner_result" "$manager_rc"
  exit "$manager_rc"
fi

echo "usage: $0 start ROLE REPORT_DIR command... | stop REPORT_DIR" >&2
exit 2
