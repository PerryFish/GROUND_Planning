#!/usr/bin/env bash
set -euo pipefail

ROOT=${ROOT:-/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping}
SOURCE_MODE=${SOURCE_MODE:-derived-bag}
RATE=${RATE:-0.5}
VISUAL=${VISUAL:-1}
HEARTBEAT_SEC=${HEARTBEAT_SEC:-10}
FULL_RUN_WALL_TIMEOUT_SEC=${FULL_RUN_WALL_TIMEOUT_SEC:-1050}
POST_BAG_GRACE_SEC=${POST_BAG_GRACE_SEC:-5}
CLEANUP_TIMEOUT_SEC=${CLEANUP_TIMEOUT_SEC:-30}
REPORT_ROOT=${REPORT_ROOT:-$ROOT/reports/p13x_full_derived_shadow}
FAST_LIVO_BAG=${FAST_LIVO_BAG:-$ROOT/derived_rosbags/rosbag2_v6_fast_livo_p10_v6_p10_20260710_212013}
run_mode=$([ "$SOURCE_MODE" = live ] && echo live_shadow || echo full_derived_shadow)

# shellcheck disable=SC1091
source "$ROOT/host_runtime/p13u/p13u_probe_common.sh"
# shellcheck disable=SC1091
source "$ROOT/host_runtime/p13q/p13q_supervisor.sh"

if [ "$SOURCE_MODE" = derived-bag ] && [ ! -d "$FAST_LIVO_BAG" ]; then
  printf 'P13X_FAILURE_CLASS=DERIVED_BAG_NOT_FOUND\n' >&2
  exit 83
fi

cleanup_done=0
P13X_FAILURE_CLASS=NONE
CURRENT_STAGE=PREFLIGHT
cleanup() {
  local original_rc=$? cleanup_rc=0
  trap - EXIT INT TERM
  if [ "$cleanup_done" != 1 ] && [ -n "${REPORT_DIR:-}" ]; then
    CURRENT_STAGE=CLEANUP
    p13q_update_current_stage "$REPORT_DIR" CLEANUP "$$" || true
    if timeout --signal=TERM "${CLEANUP_TIMEOUT_SEC}s" "$P13U_PM" stop "$REPORT_DIR"; then :; else cleanup_rc=$?; fi
  fi
  if [ -n "${REPORT_DIR:-}" ]; then
    p13c_stale_planner_precheck "$REPORT_DIR" >/dev/null 2>&1 || true
    printf 'main_flow_exit_code=%s\ncleanup_exit_code=%s\ncurrent_stage=%s\nfailure_class=%s\n' \
      "$original_rc" "$cleanup_rc" "$CURRENT_STAGE" "$P13X_FAILURE_CLASS" > "$REPORT_DIR/evidence/full_exit_status.env"
  fi
  exit "$original_rc"
}
trap cleanup EXIT
trap 'P13X_FAILURE_CLASS=USER_INTERRUPTED; exit 130' INT
trap 'P13X_FAILURE_CLASS=USER_INTERRUPTED; exit 143' TERM

p13u_initialize_probe "$REPORT_ROOT" p13x_full_derived_shadow
mkdir -p "$REPORT_DIR/state"
p13x_stage() {
  CURRENT_STAGE=$1
  p13q_update_current_stage "$REPORT_DIR" "$CURRENT_STAGE" "$$"
  cp "$REPORT_DIR/evidence/current_stage.env" "$REPORT_DIR/state/current_stage.env"
  printf 'P13X_STAGE=%s\n' "$CURRENT_STAGE"
}
p13x_stage PREFLIGHT
printf 'mode=%s\nsource=%s\nrate=%s\n' "$run_mode" "$SOURCE_MODE" "$RATE" > "$REPORT_DIR/evidence/run_contract.env"

# Runtime monitor is started before any input so endurance counters are fresh.
p13x_stage START_LOCALIZATION_INPUT
"$P13U_PM" start runtime_monitor "$REPORT_DIR" python3 "$ROOT/host_runtime/p13x/p13x_endurance_monitor.py" \
  --output-env "$REPORT_DIR/evidence/p13x_runtime_metrics.env" >/dev/null
"$P13U_PM" start cmd_vel_monitor "$REPORT_DIR" python3 "$ROOT/host_runtime/p13/tools/p13_cmd_vel_monitor.py" \
  --csv "$REPORT_DIR/evidence/cmd_vel_monitor.csv" --json "$REPORT_DIR/evidence/cmd_vel_monitor.json" >/dev/null
"$P13U_PM" start planar_tf_bridge "$REPORT_DIR" python3 "$ROOT/host_runtime/p13c/tools/p13c_planar_tf_bridge.py" \
  --ros-args -r __ns:=/p13c -r __node:=ground_tf_bridge -p use_sim_time:=true >/dev/null
p13x_stage START_MAPPING
"$P13U_PM" start raytrace_projector "$REPORT_DIR" ros2 run p12_canonical_map_tools p12_ground_raytrace_projector \
  --ros-args -r __ns:=/p13c -r __node:=raytrace_projector -p use_sim_time:=true -p cloud_topic:=/cloud_registered \
  -p odom_topic:=/ground/odom -p map_topic:=/map -p debug_map_topic:=/p12/map -p map_frame:=map \
  -p resolution:=0.20 -p origin_x:=-28.8 -p origin_y:=-28.8 -p width_m:=54.0 -p height_m:=55.6 \
  -p point_stride:=6 -p max_ray_range:=20.0 -p height_mode:=global -p obstacle_z_min:=0.10 \
  -p obstacle_z_max:=1.80 -p minimum_observations:=2 -p metrics_csv:="$REPORT_DIR/evidence/projector_metrics.csv" >/dev/null
"$P13U_PM" start bag_record "$REPORT_DIR" ros2 bag record -o "$REPORT_DIR/evidence/full_derived_recording" \
  /map /ground/odom /tf /tf_static /p13c/explore/raw_goal /p13c/explore/forwarded_goal /p13c/explore/path >/dev/null
if [ "$SOURCE_MODE" = derived-bag ]; then
  "$P13U_PM" start bag_play "$REPORT_DIR" ros2 bag play "$FAST_LIVO_BAG" --clock --rate "$RATE" \
    --topics /aft_mapped_to_init /cloud_registered /tf /tf_static /path >/dev/null
fi
if [ "$VISUAL" = 1 ]; then
  "$P13U_PM" start rviz "$REPORT_DIR" rviz2 -d "$ROOT/host_runtime/p13c/rviz/p13c_full_pipeline.rviz" >/dev/null
fi

p13x_stage WAIT_MAP
python3 "$ROOT/host_runtime/p13/tools/p13_readiness_gate.py" --timeout 240 --map-topic /map \
  --global-frame map --robot-frame base_footprint --footprint-radius 0.30 \
  --output-json "$REPORT_DIR/evidence/readiness.json"
cp "$ROOT/host_runtime/p13u/config/p13u_nav2_params.yaml" "$REPORT_DIR/config/p13x_nav2_params.yaml"
p13x_stage START_PLANNER
"$P13U_PM" start planner_server "$REPORT_DIR" ros2 run nav2_planner planner_server --ros-args \
  -r __ns:=/p13c -r __node:=planner_server --params-file "$REPORT_DIR/config/p13x_nav2_params.yaml" >/dev/null
p13x_stage WAIT_COSTMAP
p13c_planner_readiness_gate "$REPORT_DIR" /p13c/planner_server "$REPORT_DIR/logs/planner_server.log"
p13u_wait_costmap_ready
p13c_compute_action_contract_gate "$REPORT_DIR" /p13c/planner_server "$REPORT_DIR/logs/planner_server.log"

p13x_stage START_GUARD
"$P13U_PM" start explore_goal_guard "$REPORT_DIR" python3 "$ROOT/host_runtime/p13/tools/p13_explore_goal_guard.py" \
  --navigate-action "$P13C_NAVIGATE_ACTION" --compute-action "$P13C_COMPUTE_ACTION" --map-topic /map \
  --costmap-topic /p13c/global_costmap/costmap --odom-topic /ground/odom --global-frame map \
  --robot-frame base_footprint --duration 900 --output-dir "$REPORT_DIR/evidence" \
  --ros-args -r __ns:=/p13c -r __node:=explore_goal_guard -p use_sim_time:=true >/dev/null
p13c_node_ready_gate "$REPORT_DIR" VERIFY_GOAL_GUARD_NODE_READY /p13c/explore_goal_guard "$REPORT_DIR/logs/explore_goal_guard.log"
p13c_action_fqn_contract_gate "$REPORT_DIR" navigate "$P13C_NAVIGATE_ACTION" \
  "$P13C_NAMESPACED_NAVIGATE_ACTION" /p13c/explore_goal_guard "$REPORT_DIR/logs/explore_goal_guard.log"

explore_args=(--ros-args -r __ns:=/p13c -r __node:=explore_lite "${explore_action_remaps[@]}"
  -p use_sim_time:=true -p navigate_action_name:="$P13C_NAVIGATE_ACTION" -p costmap_topic:=/map
  -p costmap_updates_topic:=/map_updates -p robot_base_frame:=base_footprint -p global_frame:=map
  -p planner_frequency:=0.2 -p progress_timeout:=60.0 -p visualize:=true -p min_frontier_size:=0.5 --log-level debug)
p13x_stage START_EXPLORE
"$P13U_PM" start explore_lite "$REPORT_DIR" ros2 run explore_lite explore "${explore_args[@]}" >/dev/null
p13c_process_alive_gate "$REPORT_DIR" explore_lite /p13c/explore_lite >/dev/null
p13q_explore_action_contract_gate "$REPORT_DIR"

p13x_stage OBSERVING
heartbeat_file="$REPORT_DIR/evidence/full_derived_heartbeat.csv"
printf 'wall_time,wall_elapsed_sec,bag_stamp,bag_play_alive,bag_play_completed,clock_advancing,cloud_registered_count,ground_odom_count,map_message_count,frontier_message_count,raw_goal_count,raw_distinct_goal_count,guard_received_goal_count,planner_call_count,planner_success_count,forwarded_goal_count,nonzero_cmd_vel_count,planner_alive,guard_alive,explore_alive\n' > "$heartbeat_file"
start_wall=$(date +%s)
last_heartbeat=0
bag_completed_at=0
while :; do
  now=$(date +%s); elapsed=$((now - start_wall))
  metrics="$REPORT_DIR/evidence/p13x_runtime_metrics.env"
  metric() { awk -F= -v k="$1" '$1==k {print $2; exit}' "$metrics" 2>/dev/null || printf '0'; }
  bag_state=COMPLETED
  if [ "$SOURCE_MODE" = derived-bag ]; then bag_state=$(p13q_role_state "$REPORT_DIR" bag_play); fi
  cloud=$(metric cloud_registered_count); odom=$(metric ground_odom_count); map_count=$(metric map_count); tf_count=$(metric tf_count)
  frontier=$(metric frontier_count); raw=$(metric raw_goal_count); distinct=$(metric raw_distinct_goal_count); forwarded=$(metric forwarded_goal_count)
  clock=$(metric clock_latest); stall=$(metric clock_stall_wall_sec); cmd_count=$(python3 -c 'import json; import sys; p=sys.argv[1]; print(json.load(open(p)).get("nonzero_cmd_vel_total_count",0))' "$REPORT_DIR/evidence/cmd_vel_monitor.json" 2>/dev/null || echo 0)
  calls=$(awk 'NR>1 {n++} END {print n+0}' "$REPORT_DIR/evidence/goal_planner_results.csv" 2>/dev/null || echo 0)
  successes=$(awk -F, 'NR>1 && $6=="True" {n++} END {print n+0}' "$REPORT_DIR/evidence/goal_planner_results.csv" 2>/dev/null || echo 0)
  received=$(awk 'NR>1 {n++} END {print n+0}' "$REPORT_DIR/evidence/raw_goal_metrics.csv" 2>/dev/null || echo "$raw")
  planner_alive=$([ "$(p13q_role_state "$REPORT_DIR" planner_server)" = ALIVE ] && echo 1 || echo 0)
  guard_alive=$([ "$(p13q_role_state "$REPORT_DIR" explore_goal_guard)" = ALIVE ] && echo 1 || echo 0)
  explore_alive=$([ "$(p13q_role_state "$REPORT_DIR" explore_lite)" = ALIVE ] && echo 1 || echo 0)
  if [ $((now - last_heartbeat)) -ge "$HEARTBEAT_SEC" ] || [ "$last_heartbeat" -eq 0 ]; then
    printf '%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s\n' \
      "$(date --iso-8601=seconds)" "$elapsed" "$clock" "$([ "$bag_state" = ALIVE ] && echo 1 || echo 0)" \
      "$([ "$bag_state" = COMPLETED ] && echo 1 || echo 0)" "$stall" "$cloud" "$odom" "$map_count" "$frontier" "$raw" "$distinct" "$received" "$calls" "$successes" "$forwarded" "$cmd_count" "$planner_alive" "$guard_alive" "$explore_alive" >> "$heartbeat_file"
    printf 'P13X_HEARTBEAT mode=%s wall_elapsed_sec=%s source_alive=%s map_ready=%s costmap_ready=%s frontier_count=%s planner_success_count=%s forwarded_goal_count=%s cmd_vel_nonzero_count=%s\n' \
      "$run_mode" \
      "$elapsed" "$([ "$bag_state" = ALIVE ] && echo 1 || echo 0)" "$([ "$map_count" -gt 0 ] && echo 1 || echo 0)" \
      "$([ -f "$REPORT_DIR/evidence/costmap_readiness.env" ] && grep -q '^result=PASS$' "$REPORT_DIR/evidence/costmap_readiness.env" && echo 1 || echo 0)" \
      "$frontier" "$successes" "$forwarded" "$cmd_count"
    p13q_update_current_stage "$REPORT_DIR" OBSERVING "$$"
    cp "$REPORT_DIR/evidence/current_stage.env" "$REPORT_DIR/state/current_stage.env"
    printf 'mode=%s\nwall_elapsed_sec=%s\nsource_alive=%s\nmap_ready=%s\ncostmap_ready=%s\nfrontier_count=%s\nplanner_success_count=%s\nforwarded_goal_count=%s\ncmd_vel_nonzero_count=%s\n' \
      "$run_mode" \
      "$elapsed" "$([ "$bag_state" = ALIVE ] && echo 1 || echo 0)" "$([ "$map_count" -gt 0 ] && echo 1 || echo 0)" \
      "$([ -f "$REPORT_DIR/evidence/costmap_readiness.env" ] && grep -q '^result=PASS$' "$REPORT_DIR/evidence/costmap_readiness.env" && echo 1 || echo 0)" \
      "$frontier" "$successes" "$forwarded" "$cmd_count" > "$REPORT_DIR/state/latest_heartbeat.env"
    printf '{"mode":"%s","wall_elapsed_sec":%s,"source_alive":%s,"map_ready":%s,"costmap_ready":%s,"frontier_count":%s,"planner_success_count":%s,"forwarded_goal_count":%s,"cmd_vel_nonzero_count":%s}\n' \
      "$run_mode" "$elapsed" "$([ "$bag_state" = ALIVE ] && echo true || echo false)" "$([ "$map_count" -gt 0 ] && echo true || echo false)" \
      "$([ -f "$REPORT_DIR/evidence/costmap_readiness.env" ] && grep -q '^result=PASS$' "$REPORT_DIR/evidence/costmap_readiness.env" && echo true || echo false)" \
      "$frontier" "$successes" "$forwarded" "$cmd_count" > "$REPORT_DIR/state/runtime_status.json"
    last_heartbeat=$now
  fi
  if [ "$SOURCE_MODE" = derived-bag ] && [ "$bag_state" = COMPLETED ]; then
    if [ "$bag_completed_at" -eq 0 ]; then
      bag_completed_at=$now
      printf 'BAG_PLAYBACK_COMPLETED\n'
      printf 'bag_playback_completed=True\nbag_playback_natural_exit=True\nbag_exit_wall_time=%s\n' \
        "$(date --iso-8601=seconds)" > "$REPORT_DIR/evidence/bag_playback_completion.env"
    fi
    CURRENT_STAGE=BAG_COMPLETED
    p13q_update_current_stage "$REPORT_DIR" BAG_COMPLETED "$$"
    [ $((now - bag_completed_at)) -ge "$POST_BAG_GRACE_SEC" ] && break
  elif [ "$SOURCE_MODE" = live ] && [ "$elapsed" -ge "${RUNTIME_SEC:-300}" ]; then
    CURRENT_STAGE=COMPLETE
    break
  fi
  if [ "$elapsed" -ge "$FULL_RUN_WALL_TIMEOUT_SEC" ]; then P13X_FAILURE_CLASS=BAG_PLAYBACK_TIMEOUT; exit 84; fi
  if [ "$SOURCE_MODE" = derived-bag ] && [ "$bag_state" = EXITED ]; then P13X_FAILURE_CLASS=BAG_PLAYBACK_EARLY_EXIT; exit 85; fi
  if [ "$SOURCE_MODE" = derived-bag ] && [ "$bag_state" = ALIVE ] && awk -v s="$stall" 'BEGIN {exit !(s >= 10)}'; then P13X_FAILURE_CLASS=CLOCK_STALLED_WHILE_BAG_ALIVE; exit 86; fi
  sleep 1
done

if p13u_stop_stack; then
  cleanup_done=1
else
  cleanup_rc=$?
  P13X_FAILURE_CLASS=CLEANUP_INCOMPLETE
  exit "$cleanup_rc"
fi
p13c_stale_planner_precheck "$REPORT_DIR" >/dev/null 2>&1 || true
if [ "$SOURCE_MODE" = live ]; then
  live_nonzero=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("nonzero_cmd_vel_total_count",-1))' "$REPORT_DIR/evidence/cmd_vel_monitor.json")
  [ "$live_nonzero" -eq 0 ] || { P13X_FAILURE_CLASS=NONZERO_CMD_VEL_DETECTED; exit 87; }
  printf 'result=PASS_LIVE_DEPLOYMENT_SHADOW\nnonzero_cmd_vel_count=0\n' > "$REPORT_DIR/evidence/probe_result.env"
  printf 'current_stage=COMPLETE\n' > "$REPORT_DIR/state/current_stage.env"
  touch "$REPORT_DIR/state/COMPLETE"
  printf 'P13X_LIVE_DEPLOYMENT_SHADOW=PASS\nreport=%s\n' "$REPORT_DIR"
  exit 0
fi
python3 "$ROOT/host_runtime/p13x/p13x_summarize.py" "$REPORT_DIR" || summary_rc=$?
summary_rc=${summary_rc:-0}
if [ "$summary_rc" -ne 0 ]; then exit "$summary_rc"; fi
printf 'result=PASS_FULL_DERIVED_SHADOW\n' > "$REPORT_DIR/evidence/probe_result.env"
printf 'current_stage=COMPLETE\n' > "$REPORT_DIR/state/current_stage.env"
touch "$REPORT_DIR/state/COMPLETE"
printf 'P13X_FULL_DERIVED_SHADOW=PASS\nreport=%s\n' "$REPORT_DIR"
