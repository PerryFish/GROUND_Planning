#!/usr/bin/env bash

p13c_allocate_report_dir() {
  local report_root=$1 prefix=$2 stamp candidate attempt=0
  mkdir -p "$report_root"
  while (( attempt < 100 )); do
    stamp=$(date +%Y%m%d_%H%M%S_%N)
    candidate="$report_root/${prefix}_${stamp}_$$"
    if mkdir "$candidate" 2>/dev/null; then
      printf '%s\n' "$candidate"
      return 0
    fi
    attempt=$((attempt + 1))
  done
  printf 'UNABLE_TO_ALLOCATE_UNIQUE_REPORT_DIR root=%s\n' "$report_root" >&2
  return 70
}

p13c_stage_timeline_init() {
  local report_dir=$1
  printf 'wall_time,stage,result,pid,detail,log_path\n' > "$report_dir/evidence/stage_timeline.csv"
}

p13c_csv_field() {
  local value=${1//$'\n'/ }
  value=${value//\"/\"\"}
  printf '"%s"' "$value"
}

p13c_stage_event() {
  local report_dir=$1 stage=$2 result=$3 pid=${4:-} detail=${5:-} log_path=${6:-}
  {
    p13c_csv_field "$(date --iso-8601=ns)"
    printf ','
    p13c_csv_field "$stage"
    printf ','
    p13c_csv_field "$result"
    printf ','
    p13c_csv_field "$pid"
    printf ','
    p13c_csv_field "$detail"
    printf ','
    p13c_csv_field "$log_path"
    printf '\n'
  } >> "$report_dir/evidence/stage_timeline.csv"
  if declare -F p13q_update_current_stage >/dev/null 2>&1; then
    p13q_update_current_stage "$report_dir" "$stage" "$$"
  fi
}

p13c_manifest_role_record() {
  local report_dir=$1 role=$2 manifest="$report_dir/pids/process_manifest.tsv"
  awk -F '\t' -v role="$role" '$1 == role {record=$2 "|" $3 "|" $4} END {print record}' "$manifest"
}

p13c_increment_metric() {
  local metrics_file=$1 key=$2 current tmp
  current=$(awk -F= -v key="$key" '$1 == key {print $2; exit}' "$metrics_file" 2>/dev/null)
  current=${current:-0}
  tmp="${metrics_file}.tmp.$$"
  awk -F= -v key="$key" -v value="$((current + 1))" '
    BEGIN {updated=0}
    $1 == key {print key "=" value; updated=1; next}
    {print}
    END {if (!updated) print key "=" value}
  ' "$metrics_file" > "$tmp"
  mv "$tmp" "$metrics_file"
}

p13c_process_alive_gate() {
  local report_dir=$1 role=$2 expected_node=${3:-}
  local wait_seconds=${P13C_LIVENESS_WAIT_SEC:-2} record wrapper child ticks pid current_ticks
  local log_path="$report_dir/logs/${role}.log" exit_file="$report_dir/logs/${role}.exit_code"
  local node_output node_rc=0 node_found=0 process_rc

  sleep "$wait_seconds"
  record=$(p13c_manifest_role_record "$report_dir" "$role")
  IFS='|' read -r wrapper child ticks <<< "$record"
  pid=${child:-$wrapper}
  if [ -z "$pid" ] || ! kill -0 "$pid" 2>/dev/null; then
    process_rc=UNKNOWN
    [ -s "$exit_file" ] && process_rc=$(<"$exit_file")
    p13c_increment_metric "$report_dir/evidence/runtime_process_metrics.env" unexpected_early_exit_count
    p13c_stage_event "$report_dir" "$CURRENT_STAGE" FAIL "$pid" "PROCESS_DIED_EARLY exit_code=$process_rc" "$log_path"
    printf 'PROCESS_DIED_EARLY role=%s\nprocess_exit_code=%s\nlog_path=%s\nlast_50_log_lines=\n' "$role" "$process_rc" "$log_path" >&2
    tail -n 50 "$log_path" >&2 || true
    return 41
  fi
  current_ticks=$(awk '{print $22}' "/proc/$pid/stat" 2>/dev/null || true)
  if [ -z "$ticks" ] || [ "$current_ticks" != "$ticks" ]; then
    p13c_increment_metric "$report_dir/evidence/runtime_process_metrics.env" unexpected_early_exit_count
    p13c_stage_event "$report_dir" "$CURRENT_STAGE" FAIL "$pid" "PROCESS_START_TIME_MISMATCH" "$log_path"
    printf 'PROCESS_DIED_EARLY role=%s\nprocess_exit_code=START_TIME_MISMATCH\nlog_path=%s\nlast_50_log_lines=\n' "$role" "$log_path" >&2
    tail -n 50 "$log_path" >&2 || true
    return 42
  fi
  if [ -s "$log_path" ] && grep -Eq 'Traceback \(most recent call last\)|(^|[^A-Za-z])FATAL([^A-Za-z]|$)|ParameterAlreadyDeclaredException|ModuleNotFoundError|ImportError' "$log_path"; then
    p13c_increment_metric "$report_dir/evidence/runtime_process_metrics.env" unexpected_early_exit_count
    p13c_stage_event "$report_dir" "$CURRENT_STAGE" FAIL "$pid" "FATAL_LOG_PATTERN" "$log_path"
    printf 'PROCESS_DIED_EARLY role=%s\nprocess_exit_code=FATAL_LOG_PATTERN\nlog_path=%s\nlast_50_log_lines=\n' "$role" "$log_path" >&2
    tail -n 50 "$log_path" >&2 || true
    return 43
  fi

  if [ -n "$expected_node" ] && [ "${P13C_SKIP_NODE_CHECK:-0}" != "1" ]; then
    if node_output=$(timeout 5s env ROS2CLI_DISABLE_DAEMON=1 ros2 node list 2>"$report_dir/evidence/liveness_${role}_node_list.stderr"); then
      node_rc=0
    else
      node_rc=$?
    fi
    printf '%s' "$node_output" > "$report_dir/evidence/liveness_${role}_node_list.txt"
    if (( node_rc != 0 )); then
      p13c_stage_event "$report_dir" "$CURRENT_STAGE" FAIL "$pid" "ROS2_NODE_LIST_FAILED rc=$node_rc" "$log_path"
      printf 'PROCESS_LIVENESS_NODE_PROBE_FAILED role=%s rc=%s\n' "$role" "$node_rc" >&2
      return 44
    fi
    if printf '%s\n' "$node_output" | grep -Fxq "$expected_node"; then
      node_found=1
    fi
    if (( node_found == 0 )); then
      p13c_stage_event "$report_dir" "$CURRENT_STAGE" FAIL "$pid" "EXPECTED_NODE_NOT_FOUND node=$expected_node" "$log_path"
      printf 'PROCESS_NODE_NOT_FOUND role=%s node=%s log_path=%s\n' "$role" "$expected_node" "$log_path" >&2
      return 45
    fi
  fi

  p13c_stage_event "$report_dir" "$CURRENT_STAGE" PASS "$pid" "process_alive node=${expected_node:-NOT_REQUIRED}" "$log_path"
  printf '%s\n' "$pid"
}

p13c_planner_timeline_init() {
  local report_dir=$1
  printf 'wall_time,elapsed_sec,planner_pid_alive,graph_query_rc,node_found,lifecycle_state,compute_action_server_count,observed_node_count,detail\n' \
    > "$report_dir/evidence/planner_discovery_timeline.csv"
}

p13c_planner_timeline_event() {
  local report_dir=$1 elapsed=$2 alive=$3 graph_rc=$4 node_found=$5 lifecycle=$6 action_count=$7 node_count=$8 detail=$9
  {
    p13c_csv_field "$(date --iso-8601=ns)"; printf ','
    p13c_csv_field "$elapsed"; printf ','
    p13c_csv_field "$alive"; printf ','
    p13c_csv_field "$graph_rc"; printf ','
    p13c_csv_field "$node_found"; printf ','
    p13c_csv_field "$lifecycle"; printf ','
    p13c_csv_field "$action_count"; printf ','
    p13c_csv_field "$node_count"; printf ','
    p13c_csv_field "$detail"; printf '\n'
  } >> "$report_dir/evidence/planner_discovery_timeline.csv"
}

p13c_elapsed_seconds() {
  local start_ns=$1 now_ns
  now_ns=$(date +%s%N)
  awk -v start="$start_ns" -v now="$now_ns" 'BEGIN {printf "%.3f", (now-start)/1000000000}'
}

p13c_planner_process_identity() {
  local report_dir=$1 role=${2:-planner_server}
  local record wrapper child ticks expected_cmd expected_exe pid current_ticks state log_path exit_file process_rc current_cmd current_exe
  log_path="$report_dir/logs/${role}.log"
  exit_file="$report_dir/logs/${role}.exit_code"
  record=$(awk -F '\t' -v role="$role" '$1 == role {printf "%s\037%s\037%s\037%s\037%s", $2, $3, $4, $6, $7}' "$report_dir/pids/process_manifest.tsv")
  IFS=$'\x1f' read -r wrapper child ticks expected_cmd expected_exe <<< "$record"
  pid=${child:-$wrapper}
  if [ -z "$wrapper" ] || ! kill -0 "$wrapper" 2>/dev/null || [ -z "$pid" ] || ! kill -0 "$pid" 2>/dev/null; then
    process_rc=UNKNOWN
    [ -s "$exit_file" ] && process_rc=$(<"$exit_file")
    p13c_increment_metric "$report_dir/evidence/runtime_process_metrics.env" unexpected_early_exit_count
    printf 'PROCESS_DIED_EARLY role=%s process_exit_code=%s log_path=%s\nlast_100_log_lines=\n' "$role" "$process_rc" "$log_path" >&2
    tail -n 100 "$log_path" >&2 || true
    return 41
  fi
  current_ticks=$(awk '{print $22}' "/proc/$pid/stat" 2>/dev/null || true)
  state=$(awk '{print $3}' "/proc/$pid/stat" 2>/dev/null || true)
  current_cmd=$(tr '\0' ' ' < "/proc/$pid/cmdline" 2>/dev/null || true)
  current_exe=$(readlink -f "/proc/$pid/exe" 2>/dev/null || true)
  if [ -z "$ticks" ] || [ "$current_ticks" != "$ticks" ] || [ "$state" = Z ] || \
     [ "$current_cmd" != "$expected_cmd" ] || [ "$current_exe" != "$expected_exe" ]; then
    p13c_increment_metric "$report_dir/evidence/runtime_process_metrics.env" unexpected_early_exit_count
    printf 'PROCESS_DIED_EARLY role=%s process_exit_code=IDENTITY_OR_ZOMBIE log_path=%s\nlast_100_log_lines=\n' "$role" "$log_path" >&2
    tail -n 100 "$log_path" >&2 || true
    return 42
  fi
  if [ -s "$log_path" ] && grep -Eq 'Traceback \(most recent call last\)|(^|[^A-Za-z])FATAL([^A-Za-z]|$)|ParameterAlreadyDeclaredException|ModuleNotFoundError|ImportError' "$log_path"; then
    p13c_increment_metric "$report_dir/evidence/runtime_process_metrics.env" unexpected_early_exit_count
    printf 'PROCESS_DIED_EARLY role=%s process_exit_code=FATAL_LOG_PATTERN log_path=%s\nlast_100_log_lines=\n' "$role" "$log_path" >&2
    tail -n 100 "$log_path" >&2 || true
    return 43
  fi
  printf '%s\n' "$pid"
}

p13c_planner_readiness_gate() {
  local report_dir=$1 expected_node=${2:-/p13c/planner_server} log_path=$3
  local node_timeout=${PLANNER_NODE_READY_TIMEOUT_SEC:-30}
  local poll=${PLANNER_NODE_POLL_INTERVAL_SEC:-1}
  local lifecycle_timeout=${PLANNER_LIFECYCLE_TIMEOUT_SEC:-45}
  local action_timeout=${PLANNER_ACTION_READY_TIMEOUT_SEC:-45}
  local start_ns elapsed attempt=0 pid node_output graph_rc node_found node_count lifecycle_state lifecycle_start action_count

  P13C_PLANNER_FAILURE_CLASS=
  P13C_PLANNER_PROCESS_ALIVE=0
  P13C_PLANNER_NODE_FOUND=0
  P13C_PLANNER_LIFECYCLE_STATE=NOT_QUERIED
  P13C_PLANNER_DISCOVERY_ELAPSED_SEC=0
  P13C_PLANNER_GRAPH_QUERY_RC=NOT_RUN
  P13C_PLANNER_ACTION_SERVER_COUNT=0
  p13c_planner_timeline_init "$report_dir"
  start_ns=$(date +%s%N)

  CURRENT_STAGE=VERIFY_PLANNER_PROCESS_ALIVE
  echo "$CURRENT_STAGE"
  if pid=$(p13c_planner_process_identity "$report_dir" planner_server); then
    P13C_PLANNER_PROCESS_ALIVE=1
    p13c_stage_event "$report_dir" "$CURRENT_STAGE" PASS "$pid" process_alive "$log_path"
  else
    gate_rc=$?
    P13C_PLANNER_FAILURE_CLASS=PROCESS_DIED_EARLY
    p13c_planner_timeline_event "$report_dir" 0 0 NOT_RUN 0 NOT_QUERIED 0 0 PROCESS_DIED_EARLY
    p13c_stage_event "$report_dir" "$CURRENT_STAGE" FAIL "" PROCESS_DIED_EARLY "$log_path"
    return "$gate_rc"
  fi

  CURRENT_STAGE=WAIT_PLANNER_NODE_DISCOVERY
  echo "$CURRENT_STAGE"
  while :; do
    elapsed=$(p13c_elapsed_seconds "$start_ns")
    P13C_PLANNER_DISCOVERY_ELAPSED_SEC=$elapsed
    if pid=$(p13c_planner_process_identity "$report_dir" planner_server); then
      P13C_PLANNER_PROCESS_ALIVE=1
    else
      gate_rc=$?
      P13C_PLANNER_PROCESS_ALIVE=0
      P13C_PLANNER_FAILURE_CLASS=PROCESS_DIED_EARLY
      p13c_planner_timeline_event "$report_dir" "$elapsed" 0 NOT_RUN 0 NOT_QUERIED 0 0 PROCESS_DIED_EARLY
      return "$gate_rc"
    fi
    attempt=$((attempt + 1))
    if node_output=$(timeout 5s env ROS2CLI_DISABLE_DAEMON=1 ros2 node list 2>"$report_dir/evidence/planner_discovery_attempt_$(printf '%03d' "$attempt").stderr"); then
      graph_rc=0
    else
      graph_rc=$?
    fi
    printf '%s' "$node_output" > "$report_dir/evidence/planner_discovery_attempt_$(printf '%03d' "$attempt").txt"
    P13C_PLANNER_GRAPH_QUERY_RC=$graph_rc
    node_count=$(printf '%s\n' "$node_output" | awk 'NF {count++} END {print count+0}')
    node_found=0
    printf '%s\n' "$node_output" | grep -Fxq "$expected_node" && node_found=1
    p13c_planner_timeline_event "$report_dir" "$elapsed" 1 "$graph_rc" "$node_found" NOT_QUERIED 0 "$node_count" NODE_DISCOVERY_ATTEMPT
    if [ "$graph_rc" -ne 0 ]; then
      P13C_PLANNER_FAILURE_CLASS=ROS_GRAPH_QUERY_FAILED
      p13c_stage_event "$report_dir" "$CURRENT_STAGE" FAIL "$pid" "graph_query_rc=$graph_rc" "$log_path"
      return 57
    fi
    if [ "$node_found" -eq 1 ]; then
      P13C_PLANNER_NODE_FOUND=1
      printf '%s' "$node_output" > "$report_dir/evidence/planner_node_ready_final.txt"
      echo PLANNER_NODE_DISCOVERED
      p13c_stage_event "$report_dir" "$CURRENT_STAGE" PASS "$pid" "node=$expected_node elapsed=$elapsed" "$log_path"
      break
    fi
    if awk -v elapsed="$elapsed" -v timeout="$node_timeout" 'BEGIN {exit !(elapsed >= timeout)}'; then
      P13C_PLANNER_FAILURE_CLASS=PLANNER_NODE_DISCOVERY_TIMEOUT
      p13c_stage_event "$report_dir" "$CURRENT_STAGE" FAIL "$pid" "process_alive=1 node_found=0 elapsed=$elapsed" "$log_path"
      return 58
    fi
    sleep "$poll"
  done

  CURRENT_STAGE=WAIT_PLANNER_LIFECYCLE_ACTIVE
  echo "$CURRENT_STAGE"
  : > "$report_dir/logs/planner_configure.log"
  : > "$report_dir/logs/planner_activate.log"
  lifecycle_start=$(date +%s%N)
  while :; do
    elapsed=$(p13c_elapsed_seconds "$start_ns")
    if ! pid=$(p13c_planner_process_identity "$report_dir" planner_server); then
      gate_rc=$?; P13C_PLANNER_PROCESS_ALIVE=0; P13C_PLANNER_FAILURE_CLASS=PROCESS_DIED_EARLY; return "$gate_rc"
    fi
    if lifecycle_output=$(timeout 5s env ROS2CLI_DISABLE_DAEMON=1 ros2 lifecycle get "$expected_node" 2>&1); then
      graph_rc=0
    else
      graph_rc=$?
    fi
    printf 'command_rc=%s\n%s\n' "$graph_rc" "$lifecycle_output" > "$report_dir/evidence/planner_lifecycle_active.txt"
    lifecycle_state=$(printf '%s\n' "$lifecycle_output" | awk 'NF {print tolower($0); exit}')
    P13C_PLANNER_LIFECYCLE_STATE=${lifecycle_state:-QUERY_FAILED}
    lifecycle_detail=LIFECYCLE_QUERY
    if printf '%s\n' "$lifecycle_output" | grep -Eqi 'unconfigured'; then
      lifecycle_detail=NODE_DISCOVERED_NOT_CONFIGURED
    elif printf '%s\n' "$lifecycle_output" | grep -Eqi 'inactive'; then
      lifecycle_detail=NODE_INACTIVE
    elif printf '%s\n' "$lifecycle_output" | grep -Eqi '(^|[[:space:]])active([[:space:]()]|$)'; then
      lifecycle_detail=LIFECYCLE_ACTIVE
    fi
    p13c_planner_timeline_event "$report_dir" "$elapsed" 1 "$graph_rc" 1 "$P13C_PLANNER_LIFECYCLE_STATE" 0 "$node_count" "$lifecycle_detail"
    if [ "$graph_rc" -ne 0 ]; then
      P13C_PLANNER_FAILURE_CLASS=ROS_GRAPH_QUERY_FAILED
      P13C_PLANNER_GRAPH_QUERY_RC=$graph_rc
      p13c_stage_event "$report_dir" "$CURRENT_STAGE" FAIL "$pid" "lifecycle_query_rc=$graph_rc" "$log_path"
      return 57
    fi
    if printf '%s\n' "$lifecycle_output" | grep -Eqi '(^|[[:space:]])active([[:space:]()]|$)'; then
      P13C_PLANNER_LIFECYCLE_STATE=active
      echo PLANNER_LIFECYCLE_ACTIVE
      p13c_stage_event "$report_dir" "$CURRENT_STAGE" PASS "$pid" lifecycle_active "$log_path"
      break
    fi
    if [ "$lifecycle_detail" = NODE_DISCOVERED_NOT_CONFIGURED ]; then
      timeout 10s ros2 lifecycle set "$expected_node" configure >> "$report_dir/logs/planner_configure.log" 2>&1 || true
    elif [ "$lifecycle_detail" = NODE_INACTIVE ]; then
      timeout 10s ros2 lifecycle set "$expected_node" activate >> "$report_dir/logs/planner_activate.log" 2>&1 || true
    fi
    lifecycle_elapsed=$(p13c_elapsed_seconds "$lifecycle_start")
    if awk -v elapsed="$lifecycle_elapsed" -v timeout="$lifecycle_timeout" 'BEGIN {exit !(elapsed >= timeout)}'; then
      P13C_PLANNER_FAILURE_CLASS=PLANNER_LIFECYCLE_NOT_ACTIVE
      p13c_stage_event "$report_dir" "$CURRENT_STAGE" FAIL "$pid" "state=$P13C_PLANNER_LIFECYCLE_STATE elapsed=$lifecycle_elapsed" "$log_path"
      return 59
    fi
    sleep "$poll"
  done

  CURRENT_STAGE=WAIT_COMPUTE_ACTION_READY
  echo "$CURRENT_STAGE"
  P13C_ACTION_READY_ATTEMPTS=${P13C_ACTION_READY_ATTEMPTS:-$((action_timeout * 2))}
  if p13c_compute_action_contract_gate "$report_dir" "$expected_node" "$log_path"; then
    action_count=1
    P13C_PLANNER_ACTION_SERVER_COUNT=1
    p13c_planner_timeline_event "$report_dir" "$(p13c_elapsed_seconds "$start_ns")" 1 0 1 active 1 "$node_count" COMPUTE_ACTION_READY
    printf 'action=%s\nserver_count=1\nserver_node=%s\n' "$P13C_COMPUTE_ACTION" "$expected_node" > "$report_dir/evidence/planner_compute_action_ready.txt"
    echo COMPUTE_ACTION_READY
    p13c_stage_event "$report_dir" "$CURRENT_STAGE" PASS "$pid" compute_action_ready "$log_path"
    return 0
  else
    gate_rc=$?
  fi
  action_count=$(awk -F= '$1=="observed_server_count" {print $2}' "$report_dir/evidence/planner_action_contract.env" 2>/dev/null)
  P13C_PLANNER_ACTION_SERVER_COUNT=${action_count:-0}
  case "$gate_rc" in
    54|55) P13C_PLANNER_FAILURE_CLASS=DUPLICATE_COMPUTE_ACTION_CONTRACT ;;
    56) P13C_PLANNER_FAILURE_CLASS=BLOCKED_BY_COMPUTE_ACTION_SERVER_NODE ;;
    32) P13C_PLANNER_FAILURE_CLASS=ROS_GRAPH_QUERY_FAILED ;;
    *) P13C_PLANNER_FAILURE_CLASS=COMPUTE_ACTION_DISCOVERY_TIMEOUT ;;
  esac
  p13c_planner_timeline_event "$report_dir" "$(p13c_elapsed_seconds "$start_ns")" 1 0 1 active "$P13C_PLANNER_ACTION_SERVER_COUNT" "$node_count" "$P13C_PLANNER_FAILURE_CLASS"
  return "$gate_rc"
}

p13c_failure_observation_hold() {
  local report_dir=$1 hold=${P13N_FAILURE_HOLD_SEC:-0} remaining
  [ "$hold" -gt 0 ] 2>/dev/null || return 0
  p13c_capture_command_evidence "$report_dir/evidence/failure_nodes.txt" env ROS2CLI_DISABLE_DAEMON=1 ros2 node list
  p13c_capture_command_evidence "$report_dir/evidence/failure_topics.txt" env ROS2CLI_DISABLE_DAEMON=1 ros2 topic list -t
  p13c_capture_command_evidence "$report_dir/evidence/failure_actions.txt" env ROS2CLI_DISABLE_DAEMON=1 ros2 action list -t
  ps -eo pid,ppid,state,lstart,args > "$report_dir/evidence/failure_processes.txt"
  remaining=$hold
  while [ "$remaining" -gt 0 ]; do
    printf 'P13N_FAILURE_HOLD_REMAINING_SEC=%s\n' "$remaining" >&2
    sleep 1
    remaining=$((remaining - 1))
  done
}

p13c_snapshot_nodes() {
  local report_dir=$1 stage_name=$2 output rc
    if output=$(timeout 5s env ROS2CLI_DISABLE_DAEMON=1 ros2 node list 2>"$report_dir/evidence/nodes_after_${stage_name}.stderr"); then
    rc=0
  else
    rc=$?
  fi
  printf '%s' "$output" > "$report_dir/evidence/nodes_after_${stage_name}.txt"
  if (( rc != 0 )); then
    printf 'NODE_STAGE_SNAPSHOT_FAILED stage=%s rc=%s\n' "$stage_name" "$rc" >&2
    return 46
  fi
}

p13c_node_ready_gate() {
  local report_dir=$1 stage=$2 expected_node=$3 log_path=$4
  local attempts=${P13C_NODE_READY_ATTEMPTS:-20} output rc found=0
  for _ in $(seq 1 "$attempts"); do
    if output=$(timeout 5s env ROS2CLI_DISABLE_DAEMON=1 ros2 node list 2>"$report_dir/evidence/${stage}.stderr"); then
      rc=0
    else
      rc=$?
    fi
    printf '%s' "$output" > "$report_dir/evidence/${stage}.txt"
    if (( rc != 0 )); then
      p13c_stage_event "$report_dir" "$stage" FAIL "" "ROS2_NODE_LIST_FAILED rc=$rc" "$log_path"
      return 46
    fi
    if printf '%s\n' "$output" | grep -Fxq "$expected_node"; then
      found=1
      break
    fi
    sleep 0.5
  done
  if (( found == 0 )); then
    p13c_stage_event "$report_dir" "$stage" FAIL "" "EXPECTED_NODE_NOT_FOUND node=$expected_node" "$log_path"
    return 47
  fi
  p13c_stage_event "$report_dir" "$stage" PASS "" "node=$expected_node" "$log_path"
}

p13c_action_ready_gate() {
  local report_dir=$1 stage=$2 action_name=$3 expected_count=$4 log_path=$5
  local attempts=${P13C_ACTION_READY_ATTEMPTS:-120} status count rc
  : > "$report_dir/evidence/${stage}.log"
  for _ in $(seq 1 "$attempts"); do
    if status=$(p13c_action_server_count "$action_name" "$report_dir/evidence" "$stage"); then
      rc=0
    else
      rc=$?
      p13c_stage_event "$report_dir" "$stage" FAIL "" "ROS2_ACTION_INFO_FAILED rc=$rc" "$log_path"
      return "$rc"
    fi
    printf '%s\n' "$status" >> "$report_dir/evidence/${stage}.log"
    if [[ "$status" =~ ^[0-9]+$ ]]; then
      count=$status
      if [ "$count" -eq "$expected_count" ]; then
        printf '%s\n' "$count" > "$report_dir/evidence/${action_name#/}_server_count.txt"
        p13c_stage_event "$report_dir" "$stage" PASS "" "action=$action_name server_count=$count" "$log_path"
        return 0
      fi
    fi
    sleep 0.5
  done
  p13c_stage_event "$report_dir" "$stage" FAIL "" "action=$action_name expected_server_count=$expected_count" "$log_path"
  return 48
}

p13c_capture_command_evidence() {
  local output_file=$1
  shift
  local output rc
  local command_timeout=${P13C_DIAGNOSTIC_COMMAND_TIMEOUT_SEC:-5} result
  if output=$(timeout "${command_timeout}s" "$@" 2>&1); then
    rc=0
  else
    rc=$?
  fi
  if [ "$rc" -eq 0 ]; then result=DATA_RECEIVED
  elif [ "$rc" -eq 124 ]; then result=COMMAND_TIMEOUT
  else result=COMMAND_FAILED; fi
  {
    printf 'command_rc=%s\n' "$rc"
    printf 'command_result=%s\n' "$result"
    printf 'command='
    printf '%q ' "$@"
    printf '\n%s\n' "$output"
  } > "$output_file"
  return 0
}
