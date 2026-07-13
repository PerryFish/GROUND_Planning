#!/usr/bin/env bash

p13q_manifest_pid() {
  local report_dir=$1 role=$2
  awk -F '\t' -v role="$role" '$1==role {print ($3 ? $3 : $2); exit}' "$report_dir/pids/process_manifest.tsv" 2>/dev/null
}

p13q_update_current_stage() {
  local report_dir=$1 stage=$2 main_pid=${3:-$$} now entered
  now=$(date +%s)
  entered=$now
  if [ -f "$report_dir/evidence/current_stage.env" ] && \
     grep -Fxq "current_stage=$stage" "$report_dir/evidence/current_stage.env"; then
    entered=$(awk -F= '$1=="stage_enter_wall_time" {print $2}' "$report_dir/evidence/current_stage.env")
  fi
  {
    printf 'current_stage=%s\n' "$stage"
    printf 'stage_enter_wall_time=%s\n' "$entered"
    printf 'stage_elapsed_wall_sec=%s\n' "$((now - entered))"
    printf 'main_pid=%s\n' "$main_pid"
    printf 'bag_pid=%s\n' "$(p13q_manifest_pid "$report_dir" bag_play)"
    printf 'planner_pid=%s\n' "$(p13q_manifest_pid "$report_dir" planner_server)"
    printf 'guard_pid=%s\n' "$(p13q_manifest_pid "$report_dir" explore_goal_guard)"
    printf 'explore_pid=%s\n' "$(p13q_manifest_pid "$report_dir" explore_lite)"
    printf 'last_heartbeat_wall_time=%s\n' "${P13Q_LAST_HEARTBEAT_WALL_TIME:-0}"
  } > "$report_dir/evidence/current_stage.env.tmp.$$"
  mv "$report_dir/evidence/current_stage.env.tmp.$$" "$report_dir/evidence/current_stage.env"
}

p13q_role_state() {
  local report_dir=$1 role=$2 pid exit_file
  pid=$(p13q_manifest_pid "$report_dir" "$role")
  exit_file="$report_dir/logs/${role}.exit_code"
  if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then
    printf 'ALIVE\n'
  elif [ -s "$exit_file" ] && [ "$(<"$exit_file")" = 0 ]; then
    printf 'COMPLETED\n'
  else
    printf 'EXITED\n'
  fi
}

p13q_explore_action_contract_gate() {
  local report_dir=$1
  local global_servers global_clients namespaced_servers namespaced_clients
  local timeout_sec=${EXPLORE_ACTION_CONTRACT_TIMEOUT_SEC:-20}
  local poll_sec=${EXPLORE_ACTION_CONTRACT_POLL_SEC:-1}
  local stable_sec=${EXPLORE_ACTION_STABLE_SEC:-3}
  local started now elapsed stable_started=0 global_output namespaced_output global_rc namespaced_rc
  local explore_pid initial_ticks current_ticks log_file finalized_before_cleanup=0
  explore_pid=$(p13q_manifest_pid "$report_dir" explore_lite)
  # Unit callers may provide only action-info fixtures; real runners always
  # have an explore_lite manifest entry.
  [ -n "$explore_pid" ] || explore_pid=$$
  initial_ticks=$(awk '{print $22}' "/proc/$explore_pid/stat" 2>/dev/null || true)
  log_file="$report_dir/logs/explore_lite.log"
  started=$(date +%s)
  while :; do
    now=$(date +%s); elapsed=$((now - started))
    if [ -z "$explore_pid" ] || ! kill -0 "$explore_pid" 2>/dev/null; then
      P13Q_FAILURE_CLASS=EXPLORE_PROCESS_DIED_AFTER_START
      return 67
    fi
    current_ticks=$(awk '{print $22}' "/proc/$explore_pid/stat" 2>/dev/null || true)
    if [ -n "$initial_ticks" ] && [ "$current_ticks" != "$initial_ticks" ]; then
      P13Q_FAILURE_CLASS=EXPLORE_PROCESS_DIED_AFTER_START
      return 67
    fi
    if grep -q 'Action client finalized' "$log_file" 2>/dev/null && \
       ! grep -q 'signal_handler(signum=' "$log_file" 2>/dev/null; then
      finalized_before_cleanup=1
      P13Q_FAILURE_CLASS=EXPLORE_ACTION_CLIENT_LIFETIME_LOST
      return 68
    fi
    if global_output=$(timeout 2s env ROS2CLI_DISABLE_DAEMON=1 ros2 action info /navigate_to_pose 2>&1); then global_rc=0; else global_rc=$?; fi
    if namespaced_output=$(timeout 2s env ROS2CLI_DISABLE_DAEMON=1 ros2 action info /p13c/navigate_to_pose 2>&1); then namespaced_rc=0; else namespaced_rc=$?; fi
    printf 'command_rc=%s\n%s\n' "$global_rc" "$global_output" > "$report_dir/evidence/explore_global_navigate_action_info.txt"
    printf 'command_rc=%s\n%s\n' "$namespaced_rc" "$namespaced_output" > "$report_dir/evidence/explore_namespaced_navigate_action_info.txt"
    global_servers=$(printf '%s\n' "$global_output" | p13c_parse_action_server_count_from_text)
    global_clients=$(printf '%s\n' "$global_output" | p13c_parse_action_client_count_from_text)
    namespaced_servers=$(printf '%s\n' "$namespaced_output" | p13c_parse_action_server_count_from_text)
    namespaced_clients=$(printf '%s\n' "$namespaced_output" | p13c_parse_action_client_count_from_text)
    {
      printf 'expected_action=/navigate_to_pose\nconfigured_action=/navigate_to_pose\n'
      printf 'global_server_count=%s\nglobal_client_count=%s\n' "$global_servers" "$global_clients"
      printf 'namespaced_server_count=%s\nnamespaced_client_count=%s\n' "$namespaced_servers" "$namespaced_clients"
      printf 'explore_leaf_pid=%s\nexplore_leaf_start_ticks=%s\n' "$explore_pid" "$current_ticks"
      printf 'client_finalized_before_cleanup=%s\n' "$([ "$finalized_before_cleanup" -eq 1 ] && echo true || echo false)"
    } > "$report_dir/evidence/explore_navigate_runtime_contract.env"
    if { [ "$global_servers" -eq 0 ] && [ "$namespaced_servers" -gt 0 ]; } || [ "$namespaced_clients" -gt 0 ]; then
      printf 'contract_result=EXPLORE_NAVIGATE_ACTION_FQN_MISMATCH\n' >> "$report_dir/evidence/explore_navigate_runtime_contract.env"
      P13Q_FAILURE_CLASS=EXPLORE_NAVIGATE_ACTION_FQN_MISMATCH
      return 66
    fi
    if [ "$global_servers" -eq 1 ] && [ "$global_clients" -ge 1 ] && [ "$namespaced_servers" -eq 0 ] && [ "$namespaced_clients" -eq 0 ] && \
       printf '%s\n' "$global_output" | grep -Fq /p13c/explore_goal_guard && \
       printf '%s\n' "$global_output" | grep -Fq /p13c/explore_lite; then
      [ "$stable_started" -ne 0 ] || stable_started=$now
      if [ $((now - stable_started)) -ge "$stable_sec" ]; then
        printf 'contract_result=PASS\nclient_lifetime=STABLE\n' >> "$report_dir/evidence/explore_navigate_runtime_contract.env"
        return 0
      fi
    else
      stable_started=0
    fi
    if [ "$elapsed" -ge "$timeout_sec" ]; then
      printf 'contract_result=EXPLORE_ACTION_GRAPH_DISCOVERY_TIMEOUT\n' >> "$report_dir/evidence/explore_navigate_runtime_contract.env"
      P13Q_FAILURE_CLASS=EXPLORE_ACTION_GRAPH_DISCOVERY_TIMEOUT
      return 69
    fi
    sleep "$poll_sec"
  done
}

p13q_metric() {
  local file=$1 key=$2 default=${3:-0} value
  value=$(awk -F= -v key="$key" '$1==key {print $2; exit}' "$file" 2>/dev/null)
  printf '%s\n' "${value:-$default}"
}

p13q_observe_explore() {
  local report_dir=$1 duration=${EXPLORE_OBSERVATION_SEC:-180} heartbeat=${EXPLORE_HEARTBEAT_SEC:-5}
  local clock_stall_limit=${CLOCK_STALL_WALL_TIMEOUT_SEC:-10} metrics="$report_dir/evidence/p13q_runtime_metrics.env"
  local start now elapsed next_heartbeat bag_state bag_completed_at=0 clock_latest clock_stall
  local map_count frontier_count raw_count forwarded_count path_count planner_alive guard_alive explore_alive
  local cloud_count odom_count tf_count prev_clock=NONE prev_cloud=0 prev_odom=0 prev_map=0 prev_tf=0 prev_frontier=0
  local clock_delta cloud_delta odom_delta map_delta tf_delta frontier_delta
  start=$(date +%s); next_heartbeat=$start
  printf 'BEGIN_EXPLORE_OBSERVATION\nobservation_wall_start=%s\nobservation_duration_sec=%s\nheartbeat_interval_sec=%s\n' "$start" "$duration" "$heartbeat"
  while :; do
    now=$(date +%s); elapsed=$((now - start))
    p13q_update_current_stage "$report_dir" EXPLORE_OBSERVATION "$$"
    bag_state=$(p13q_role_state "$report_dir" bag_play)
    planner_alive=$( [ "$(p13q_role_state "$report_dir" planner_server)" = ALIVE ] && echo 1 || echo 0 )
    guard_alive=$( [ "$(p13q_role_state "$report_dir" explore_goal_guard)" = ALIVE ] && echo 1 || echo 0 )
    explore_alive=$( [ "$(p13q_role_state "$report_dir" explore_lite)" = ALIVE ] && echo 1 || echo 0 )
    clock_latest=$(p13q_metric "$metrics" clock_latest NONE)
    clock_stall=$(p13q_metric "$metrics" clock_stall_wall_sec 0)
    map_count=$(p13q_metric "$metrics" map_message_count 0)
    cloud_count=$(p13q_metric "$metrics" cloud_registered_message_count 0)
    odom_count=$(p13q_metric "$metrics" ground_odom_message_count 0)
    tf_count=$(p13q_metric "$metrics" tf_message_count 0)
    frontier_count=$(p13q_metric "$metrics" frontier_message_count 0)
    raw_count=$(p13q_metric "$metrics" raw_goal_message_count 0)
    forwarded_count=$(p13q_metric "$metrics" forwarded_goal_message_count 0)
    path_count=$(p13q_metric "$metrics" planner_path_message_count 0)

    if [ "$now" -ge "$next_heartbeat" ]; then
      P13Q_LAST_HEARTBEAT_WALL_TIME=$now
      if [ "$prev_clock" = NONE ] || [ "$clock_latest" = NONE ]; then clock_delta=NA; else clock_delta=$(awk -v now="$clock_latest" -v old="$prev_clock" 'BEGIN {printf "%.6f", now-old}'); fi
      cloud_delta=$((cloud_count - prev_cloud)); odom_delta=$((odom_count - prev_odom)); map_delta=$((map_count - prev_map));
      tf_delta=$((tf_count - prev_tf)); frontier_delta=$((frontier_count - prev_frontier))
      printf 'EXPLORE_HEARTBEAT wall_elapsed_sec=%s bag_play_alive=%s bag_play_completed=%s clock_latest=%s clock_advance_delta=%s clock_stall_wall_sec=%s planner_alive=%s guard_alive=%s explore_alive=%s cloud_registered_delta=%s ground_odom_delta=%s map_delta=%s tf_delta=%s frontier_delta=%s map_message_count=%s frontier_message_count=%s raw_goal_count=%s guard_received_goal_count=%s planner_call_count=%s planner_success_count=%s forwarded_goal_count=%s current_result=%s\n' \
        "$elapsed" "$([ "$bag_state" = ALIVE ] && echo 1 || echo 0)" "$([ "$bag_state" = COMPLETED ] && echo 1 || echo 0)" \
        "$clock_latest" "$clock_delta" "$clock_stall" "$planner_alive" "$guard_alive" "$explore_alive" \
        "$cloud_delta" "$odom_delta" "$map_delta" "$tf_delta" "$frontier_delta" "$map_count" "$frontier_count" \
        "$raw_count" "$raw_count" "$path_count" "$path_count" "$forwarded_count" OBSERVING
      prev_clock=$clock_latest; prev_cloud=$cloud_count; prev_odom=$odom_count; prev_map=$map_count; prev_tf=$tf_count; prev_frontier=$frontier_count
      next_heartbeat=$((now + heartbeat))
    fi

    if [ "$raw_count" -ge 1 ] && [ "$forwarded_count" -ge 1 ] && [ "$path_count" -ge 1 ]; then
      P13Q_OBSERVATION_RESULT=PASS_EARLY
      P13Q_FAILURE_CLASS=NONE
      return 0
    fi
    if [ "$bag_state" = COMPLETED ]; then
      [ "$bag_completed_at" -ne 0 ] || bag_completed_at=$now
      printf 'bag_play_result=COMPLETED\nbag_exit_wall_time=%s\n' "$bag_completed_at" > "$report_dir/evidence/bag_play_result.env"
      if [ $((now - bag_completed_at)) -ge 5 ]; then
        P13Q_OBSERVATION_RESULT=BAG_PLAYBACK_COMPLETED
        P13Q_FAILURE_CLASS=BAG_PLAYBACK_COMPLETED_BEFORE_SMOKE_PASS
        return 64
      fi
    elif [ "$bag_state" = EXITED ]; then
      P13Q_OBSERVATION_RESULT=BAG_PLAY_FAILED
      P13Q_FAILURE_CLASS=BAG_PLAYBACK_FAILED
      return 64
    fi
    if [ "$bag_state" = ALIVE ] && awk -v stall="$clock_stall" -v limit="$clock_stall_limit" 'BEGIN {exit !(stall >= limit)}'; then
      P13Q_OBSERVATION_RESULT=CLOCK_STALLED
      P13Q_FAILURE_CLASS=CLOCK_STALLED_WHILE_BAG_PROCESS_ALIVE
      return 65
    fi
    if [ "$elapsed" -ge "$duration" ]; then
      P13Q_OBSERVATION_RESULT=OBSERVATION_TIMEOUT
      if [ "$frontier_count" -eq 0 ]; then P13Q_FAILURE_CLASS=EXPLORE_FRONTIER_PIPELINE_STALLED
      elif [ "$raw_count" -eq 0 ]; then P13Q_FAILURE_CLASS=EXPLORE_GOAL_SELECTION_STALLED
      elif [ "$forwarded_count" -eq 0 ]; then P13Q_FAILURE_CLASS=NAVIGATE_ACTION_CLIENT_CONNECTION_FAILED
      else P13Q_FAILURE_CLASS=FUNCTIONAL_ACCEPTANCE_NOT_MET; fi
      return 67
    fi
    sleep 1
  done
}
