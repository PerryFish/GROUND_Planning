#!/usr/bin/env bash

p13c_critical_node_regex='^/p13c/(ground_tf_bridge|raytrace_projector|planner_server|explore_goal_guard|explore_lite|cmd_vel_monitor|runtime_monitor)$'

p13c_node_list_checked() {
  local report_dir=$1
  local output rc stderr_file
  mkdir -p "$report_dir/evidence"
  stderr_file="$report_dir/evidence/initial_ros_node_list.stderr"

  if output=$(timeout 5s env ROS2CLI_DISABLE_DAEMON=1 ros2 node list 2>"$stderr_file"); then
    rc=0
  else
    rc=$?
  fi

  printf '%s' "$output" > "$report_dir/evidence/initial_ros_node_list.txt"
  printf 'ros2_node_list_rc=%s\n' "$rc" > "$report_dir/evidence/duplicate_graph.env"
  if (( rc != 0 )); then
    printf 'FATAL_ROS2_NODE_LIST_FAILED rc=%s\n' "$rc" >&2
    if [ -s "$stderr_file" ]; then
      sed 's/^/ros2_node_list_stderr=/' "$stderr_file" >&2
    fi
    return 31
  fi

  printf '%s' "$output"
}

p13c_count_critical_nodes_from_text() {
  awk '
    /^\/p13c\/(ground_tf_bridge|raytrace_projector|planner_server|explore_goal_guard|explore_lite|cmd_vel_monitor|runtime_monitor)$/ { count++ }
    END { print count + 0 }
  '
}

p13c_count_duplicate_critical_names_from_text() {
  awk '
    /^\/p13c\/(ground_tf_bridge|raytrace_projector|planner_server|explore_goal_guard|explore_lite|cmd_vel_monitor|runtime_monitor)$/ { count[$0]++ }
    END {
      duplicates = 0
      for (name in count) {
        if (count[name] > 1) duplicates++
      }
      print duplicates + 0
    }
  '
}

p13c_duplicate_probe() {
  local report_dir=$1
  local node_list critical_count duplicate_count

  if node_list=$(p13c_node_list_checked "$report_dir"); then
    :
  else
    return $?
  fi
  critical_count=$(printf '%s\n' "$node_list" | p13c_count_critical_nodes_from_text)
  duplicate_count=$(printf '%s\n' "$node_list" | p13c_count_duplicate_critical_names_from_text)
  {
    printf 'initial_critical_node_count=%s\n' "$critical_count"
    printf 'duplicate_critical_node_name_count=%s\n' "$duplicate_count"
  } >> "$report_dir/evidence/duplicate_graph.env"

  printf '%s %s\n' "$critical_count" "$duplicate_count"
}

p13c_stale_planner_precheck() {
  local report_dir=$1 proc_root=${P13C_PROC_ROOT:-/proc}
  local pid_dir pid executable command planner_count=0 node_count=0 node_rc=0 node_output
  mkdir -p "$report_dir/evidence"
  printf 'pid\texecutable\tcommand\n' > "$report_dir/evidence/stale_planner_processes.tsv"
  for pid_dir in "$proc_root"/[0-9]*; do
    [ -d "$pid_dir" ] || continue
    pid=${pid_dir##*/}
    executable=$(readlink -f "$pid_dir/exe" 2>/dev/null || true)
    command=$(tr '\0' ' ' < "$pid_dir/cmdline" 2>/dev/null || true)
    if [ "$executable" = /opt/ros/humble/lib/nav2_planner/planner_server ] || \
       [[ "$command" == *"/ros2 run nav2_planner planner_server"* ]]; then
      printf '%s\t%s\t%s\n' "$pid" "$executable" "$command" >> "$report_dir/evidence/stale_planner_processes.tsv"
      planner_count=$((planner_count + 1))
    fi
  done
  if node_output=$(timeout 5s env ROS2CLI_DISABLE_DAEMON=1 ros2 node list 2>&1); then
    node_rc=0
    node_count=$(printf '%s\n' "$node_output" | awk '/^\/p13c\// {count++} END {print count+0}')
  else
    node_rc=$?
  fi
  printf '%s\n' "$node_output" > "$report_dir/evidence/stale_planner_node_list.txt"
  {
    printf 'remaining_planner_process_count=%s\n' "$planner_count"
    printf 'remaining_p13c_node_count=%s\n' "$node_count"
    printf 'graph_query_rc=%s\n' "$node_rc"
    if [ "$planner_count" -eq 0 ] && [ "$node_count" -eq 0 ] && [ "$node_rc" -eq 0 ]; then
      printf 'precheck_result=PASS\n'
    else
      printf 'precheck_result=BLOCKED_BY_STALE_PLANNER_PROCESS\n'
    fi
  } > "$report_dir/evidence/stale_planner_precheck.env"
  if [ "$node_rc" -ne 0 ]; then
    printf 'STALE_PLANNER_GRAPH_QUERY_FAILED rc=%s\n' "$node_rc" >&2
    return 74
  fi
  if [ "$planner_count" -ne 0 ] || [ "$node_count" -ne 0 ]; then
    printf 'BLOCKED_BY_STALE_PLANNER_PROCESS remaining_planner_process_count=%s remaining_p13c_node_count=%s\n' \
      "$planner_count" "$node_count" >&2
    return 73
  fi
}

p13c_safe_source_ros_environment() {
  local root=${1:-/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping}
  local runtime_env=${RUNTIME_ENV:-$root/host_runtime/p13c/state/runtime.env}
  local nounset_was_enabled=0 source_rc=0
  case $- in *u*) nounset_was_enabled=1 ;; esac
  set +u
  if [ "${P13C_SKIP_ROS_SOURCE:-0}" = 1 ]; then
    if [ "$nounset_was_enabled" -eq 1 ]; then set -u; else set +u; fi
    return 0
  fi
  if [ -f /opt/ros/humble/setup.bash ]; then
    source /opt/ros/humble/setup.bash || source_rc=$?
  fi
  if [ "$source_rc" -eq 0 ] && [ -f "$runtime_env" ]; then
    set -a
    source "$runtime_env" || source_rc=$?
    set +a
  fi
  if [ "$source_rc" -eq 0 ]; then
    for setup_file in \
      "${FAST_LIVO_WS:-$root/fast_livo_reprocess_ws}/install/setup.bash" \
      "${MERGE_WS:-$root/merge_mapping_ws}/install/setup.bash" \
      "${EXPLORE_WS:-$root/p10_explore_ws}/install/setup.bash"; do
      [ -f "$setup_file" ] && source "$setup_file" || true
    done
  fi
  if [ "$nounset_was_enabled" -eq 1 ]; then set -u; else set +u; fi
  return "$source_rc"
}

p13c_parse_action_server_count_from_text() {
  awk '
    /^Action servers:[[:space:]]*[0-9]+[[:space:]]*$/ {
      line=$0
      sub(/^Action servers:[[:space:]]*/, "", line)
      sub(/[[:space:]]*$/, "", line)
      print line + 0
      found=1
      exit
    }
    /^Action servers:[[:space:]]*$/ {in_servers=1; next}
    /^Action clients:/ {in_servers=0}
    in_servers && NF {count++}
    END {if (!found) print count + 0}
  '
}

p13c_parse_action_client_count_from_text() {
  awk '
    /^Action clients:[[:space:]]*[0-9]+[[:space:]]*$/ {
      line=$0
      sub(/^Action clients:[[:space:]]*/, "", line)
      sub(/[[:space:]]*$/, "", line)
      print line + 0
      found=1
      exit
    }
    /^Action clients:[[:space:]]*$/ {in_clients=1; next}
    /^Action servers:/ {in_clients=0}
    in_clients && NF {count++}
    END {if (!found) print count + 0}
  '
}

p13c_action_server_count() {
  local action_name=$1 evidence_dir=${2:-} evidence_name
  local output rc count stderr_file stderr_text
  evidence_name=${3:-${action_name#/}}
  stderr_file=$(mktemp "${TMPDIR:-/tmp}/p13c_action_info.XXXXXX")

  if output=$(timeout 5s env ROS2CLI_DISABLE_DAEMON=1 ros2 action info "$action_name" 2>"$stderr_file"); then
    rc=0
  else
    rc=$?
  fi
  stderr_text=$(<"$stderr_file")
  if [ -n "$evidence_dir" ]; then
    mkdir -p "$evidence_dir"
    printf '%s' "$output" > "$evidence_dir/${evidence_name}_action_info.txt"
    printf '%s' "$stderr_text" > "$evidence_dir/${evidence_name}_action_info.stderr"
    printf 'action_info_rc=%s\n' "$rc" > "$evidence_dir/${evidence_name}_action_info.env"
  fi
  rm -f "$stderr_file"
  if (( rc != 0 )); then
    if printf '%s\n' "$stderr_text" | grep -Eqi 'not available|unknown action|could not find|does not exist|no action'; then
      printf '0\n'
      return 0
    fi
    printf 'ROS2_ACTION_INFO_FAILED action=%s rc=%s\n' "$action_name" "$rc" >&2
    return 32
  fi

  count=$(printf '%s\n' "$output" | p13c_parse_action_server_count_from_text)
  printf '%s\n' "$count"
}
