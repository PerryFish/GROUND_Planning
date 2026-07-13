#!/usr/bin/env bash
set -euo pipefail

ROOT=${ROOT:-/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping}
TS=$(date +%Y%m%d_%H%M%S_%N)
REPORT_ROOT=${REPORT_ROOT:-$ROOT/reports/p13c_clean_full_pipeline}
PM="$ROOT/host_runtime/p13c/p13c_process_manager.sh"
RATE=${RATE:-0.5}
DRY_RUN=${DRY_RUN:-0}
VISUAL=${VISUAL:-0}
P13I_DIAGNOSTIC=${P13I_DIAGNOSTIC:-0}
EXPLORE_OBSERVATION_SEC=${EXPLORE_OBSERVATION_SEC:-180}
EXPLORE_HEARTBEAT_SEC=${EXPLORE_HEARTBEAT_SEC:-5}
SMOKE_TOTAL_WALL_TIMEOUT_SEC=${SMOKE_TOTAL_WALL_TIMEOUT_SEC:-360}
CLOCK_STALL_WALL_TIMEOUT_SEC=${CLOCK_STALL_WALL_TIMEOUT_SEC:-10}
CLEANUP_TIMEOUT_SEC=${CLEANUP_TIMEOUT_SEC:-30}
SMOKE_WALL_START_EPOCH=$(date +%s)
P13Q_WATCHDOG_PID=

# shellcheck disable=SC1091
source "$ROOT/host_runtime/p13c/p13c_runtime_gate.sh"
if [ -n "${REPORT_DIR:-}" ]; then
  if [ -e "$REPORT_DIR" ]; then
    echo "REPORT_DIR_ALREADY_EXISTS_REFUSING_OVERWRITE path=$REPORT_DIR" >&2
    exit 71
  fi
  mkdir -p "$REPORT_DIR"
else
  REPORT_DIR=$(p13c_allocate_report_dir "$REPORT_ROOT" v6_p13c_smoke)
fi

mkdir -p "$REPORT_DIR"/{logs,evidence,config,pids} "$REPORT_ROOT"
printf '%s\n' "$REPORT_DIR" > "$REPORT_ROOT/LATEST_REPORT_PATH.txt"
# shellcheck disable=SC1091
source "$ROOT/host_runtime/p13c/p13c_common.sh"
# shellcheck disable=SC1091
source "$ROOT/host_runtime/p13c/p13c_action_contract.sh"
p13c_validate_action_contract_values
# shellcheck disable=SC1091
source "$ROOT/host_runtime/p13q/p13q_supervisor.sh"
p13c_stage_timeline_init "$REPORT_DIR"
printf 'expected_natural_exit_count=0\nunexpected_early_exit_count=0\n' > "$REPORT_DIR/evidence/runtime_process_metrics.env"

CURRENT_STAGE=INITIALIZATION
LAST_COMPLETED_STAGE=NONE
FAILURE_LINE=
FAILURE_COMMAND=
FAILURE_RC=
FAILURE_CLASS=
FAILURE_LOG=
CLEANUP_COMPLETED=0

p13c_err_handler() {
  local rc=$1 line=$2 command=$3
  FAILURE_LINE=$line
  FAILURE_COMMAND=$command
  FAILURE_RC=$rc
  FAILURE_CLASS=${FAILURE_CLASS:-RUNTIME_COMMAND_FAILED}
  FAILURE_LOG=${FAILURE_LOG:-$REPORT_DIR/logs}
  printf 'P13C_SMOKE_FAILED_STAGE=%s\nP13C_SMOKE_FAILURE_CLASS=%s\nP13C_SMOKE_FAILURE_LOG=%s\n' "$CURRENT_STAGE" "$FAILURE_CLASS" "$FAILURE_LOG" >&2
  return "$rc"
}

p13c_exit_handler() {
  local original_rc=$? cleanup_rc=0
  trap - ERR EXIT INT TERM
  if [ -n "${P13Q_WATCHDOG_PID:-}" ]; then
    kill -TERM "$P13Q_WATCHDOG_PID" 2>/dev/null || true
  fi
  if [ "$CLEANUP_COMPLETED" = 1 ]; then
    cleanup_rc=0
  elif timeout --signal=TERM "${CLEANUP_TIMEOUT_SEC}s" "$PM" stop "$REPORT_DIR"; then
      cleanup_rc=0
    else
      cleanup_rc=$?
  fi
  {
    printf 'main_flow_exit_code=%s\n' "$original_rc"
    printf 'cleanup_exit_code=%s\n' "$cleanup_rc"
    printf 'exit_stage=%s\n' "$CURRENT_STAGE"
    printf 'last_completed_stage=%s\n' "$LAST_COMPLETED_STAGE"
    printf 'failure_line=%s\n' "$FAILURE_LINE"
    printf 'failure_command=%s\n' "${FAILURE_COMMAND//$'\n'/ }"
    printf 'failure_rc=%s\n' "$FAILURE_RC"
    printf 'failure_class=%s\n' "$FAILURE_CLASS"
    printf 'primary_failure_class=%s\n' "$FAILURE_CLASS"
    printf 'failure_log=%s\n' "$FAILURE_LOG"
    printf 'planner_process_alive_at_failure=%s\n' "${P13C_PLANNER_PROCESS_ALIVE:-NOT_APPLICABLE}"
    printf 'planner_node_found=%s\n' "${P13C_PLANNER_NODE_FOUND:-NOT_APPLICABLE}"
    printf 'planner_lifecycle_state=%s\n' "${P13C_PLANNER_LIFECYCLE_STATE:-NOT_APPLICABLE}"
    printf 'planner_compute_action_server_count=%s\n' "${P13C_PLANNER_ACTION_SERVER_COUNT:-NOT_APPLICABLE}"
    printf 'graph_query_rc=%s\n' "${P13C_PLANNER_GRAPH_QUERY_RC:-NOT_APPLICABLE}"
    printf 'node_discovery_elapsed_sec=%s\n' "${P13C_PLANNER_DISCOVERY_ELAPSED_SEC:-NOT_APPLICABLE}"
  } > "$REPORT_DIR/evidence/exit_status.env"
  exit "$original_rc"
}

p13c_signal_handler() {
  local signal=$1 rc=$2
  FAILURE_LINE=$LINENO
  FAILURE_COMMAND="signal_$signal"
  FAILURE_RC=$rc
  if [ -f "$REPORT_DIR/evidence/watchdog_timeout.env" ]; then
    FAILURE_CLASS=SMOKE_TOTAL_WALL_TIMEOUT
  else
    FAILURE_CLASS=USER_INTERRUPTED
    printf 'result=INTERRUPTED\nfailure_class=USER_INTERRUPTED\n' > "$REPORT_DIR/evidence/interrupted_result.env"
  fi
  exit "$rc"
}

trap 'p13c_err_handler "$?" "$LINENO" "$BASH_COMMAND"' ERR
trap p13c_exit_handler EXIT
trap 'p13c_signal_handler INT 130' INT
trap 'p13c_signal_handler TERM 143' TERM

p13c_verify_role() {
  local role=$1 expected_node=${2:-} gate_rc
  FAILURE_LOG="$REPORT_DIR/logs/${role}.log"
  if p13c_process_alive_gate "$REPORT_DIR" "$role" "$expected_node" > "$REPORT_DIR/evidence/${role}_liveness.txt"; then
    return 0
  else
    gate_rc=$?
  fi
  FAILURE_CLASS=PROCESS_DIED_EARLY
  return "$gate_rc"
}

p13c_report_planner_gate_failure() {
  local gate_rc=$1
  FAILURE_CLASS=${P13C_PLANNER_FAILURE_CLASS:-PLANNER_READINESS_FAILED}
  FAILURE_RC=$gate_rc
  FAILURE_LINE=$LINENO
  FAILURE_COMMAND=p13c_planner_readiness_gate
  printf 'P13C_SMOKE_FAILED_STAGE=%s\n' "$CURRENT_STAGE" >&2
  printf 'P13C_SMOKE_FAILURE_CLASS=%s\n' "$FAILURE_CLASS" >&2
  printf 'PLANNER_PROCESS_ALIVE=%s\n' "${P13C_PLANNER_PROCESS_ALIVE:-UNKNOWN}" >&2
  printf 'PLANNER_NODE_FOUND=%s\n' "${P13C_PLANNER_NODE_FOUND:-UNKNOWN}" >&2
  printf 'PLANNER_LIFECYCLE_STATE=%s\n' "${P13C_PLANNER_LIFECYCLE_STATE:-UNKNOWN}" >&2
  printf 'PLANNER_DISCOVERY_ELAPSED_SEC=%s\n' "${P13C_PLANNER_DISCOVERY_ELAPSED_SEC:-UNKNOWN}" >&2
  printf 'P13C_SMOKE_FAILURE_LOG=%s\n' "$FAILURE_LOG" >&2
  p13c_failure_observation_hold "$REPORT_DIR"
}

p13c_start_event() {
  local stage=$1 role=$2
  CURRENT_STAGE=$stage
  echo "$stage"
  p13c_stage_event "$REPORT_DIR" "$stage" STARTING "" "role=$role" "$REPORT_DIR/logs/${role}.log"
}

p13c_capture_explore_params() {
  local param output rc
  : > "$REPORT_DIR/evidence/explore_runtime_params.txt"
  for param in use_sim_time navigate_action_name costmap_topic costmap_updates_topic robot_base_frame global_frame planner_frequency min_frontier_size; do
    if output=$(timeout 3s env ROS2CLI_DISABLE_DAEMON=1 ros2 param get /p13c/explore_lite "$param" 2>&1); then
      rc=0
    else
      rc=$?
    fi
    if [ "$rc" -eq 0 ]; then result=DATA_RECEIVED; elif [ "$rc" -eq 124 ]; then result=COMMAND_TIMEOUT; else result=COMMAND_FAILED; fi
    printf 'parameter=%s rc=%s result=%s output=%s\n' "$param" "$rc" "$result" "${output//$'\n'/ }" >> "$REPORT_DIR/evidence/explore_runtime_params.txt"
  done
}

CURRENT_STAGE=DOMAIN_SELECTION
if [ "$DRY_RUN" = "1" ]; then
  ROS_DOMAIN_ID=${ROS_DOMAIN_ID:-190}
  export ROS_DOMAIN_ID
else
  "$ROOT/host_runtime/p13c/p13c_select_isolated_domain.sh" >/dev/null
  # shellcheck disable=SC1091
  source "$ROOT/host_runtime/p13c/p13c_env.sh"
fi
echo "DOMAIN_READY"
LAST_COMPLETED_STAGE=DOMAIN_SELECTION

CURRENT_STAGE=INITIAL_DUPLICATE_NODE_PROBE
if [ "$DRY_RUN" = "1" ]; then
  printf 'ros2_node_list_rc=0\ninitial_critical_node_count=0\nduplicate_critical_node_name_count=0\n' > "$REPORT_DIR/evidence/duplicate_graph.env"
  : > "$REPORT_DIR/evidence/initial_ros_node_list.txt"
  : > "$REPORT_DIR/evidence/initial_ros_node_list.stderr"
  critical_count=0
  duplicate_name_count=0
else
  timeout 5s ros2 daemon stop >/dev/null 2>&1 || true
  timeout 5s ros2 daemon start >/dev/null 2>&1 || true
  if probe_result=$(p13c_duplicate_probe "$REPORT_DIR"); then
    read -r critical_count duplicate_name_count <<< "$probe_result"
  else
    probe_rc=$?
    echo "INITIAL_DUPLICATE_NODE_PROBE_FAILED rc=$probe_rc" >&2
    exit "$probe_rc"
  fi
fi

printf 'initial_critical_node_count=%s\n' "$critical_count"
printf 'duplicate_critical_node_name_count=%s\n' "$duplicate_name_count"
if (( duplicate_name_count > 0 )); then
  echo "DUPLICATE_P13C_NODE_NAMES"
  exit 2
fi
if (( critical_count > 0 )); then
  echo "RESIDUAL_P13C_GRAPH"
  exit 2
fi
echo "INITIAL_ROS_GRAPH_CLEAN"
LAST_COMPLETED_STAGE=INITIAL_DUPLICATE_NODE_PROBE
if [ "$DRY_RUN" != 1 ]; then
  CURRENT_STAGE=STALE_PLANNER_PRECHECK
  if p13c_stale_planner_precheck "$REPORT_DIR"; then
    LAST_COMPLETED_STAGE=STALE_PLANNER_PRECHECK
  else
    precheck_rc=$?
    FAILURE_CLASS=BLOCKED_BY_STALE_PLANNER_PROCESS
    FAILURE_RC=$precheck_rc
    FAILURE_COMMAND=p13c_stale_planner_precheck
    FAILURE_LOG="$REPORT_DIR/evidence/stale_planner_precheck.env"
    exit "$precheck_rc"
  fi
fi
if [ "${P13C_TEST_FAIL_STAGE:-}" = "AFTER_DUPLICATE_PROBE" ]; then
  CURRENT_STAGE=TEST_FAILURE_AFTER_DUPLICATE_PROBE
  false
fi

CURRENT_STAGE=PROCESS_MANAGER_INITIALIZATION
printf 'role\twrapper_pid\tchild_pid\tprocess_start_ticks\tparent_pid\tfull_cmdline\texecutable\treport_dir\tros_domain_id\n' > "$REPORT_DIR/pids/process_manifest.tsv"
echo "PROCESS_MANAGER_READY"
LAST_COMPLETED_STAGE=PROCESS_MANAGER_INITIALIZATION

if [ "$DRY_RUN" = "1" ]; then
  for dry_stage in CMD_VEL_MONITOR TF_BRIDGE PROJECTOR BAG_PLAY PLANNER GUARD EXPLORE; do
    CURRENT_STAGE="STARTING_${dry_stage}"
    echo "STARTING_${dry_stage}_DRY_RUN"
    LAST_COMPLETED_STAGE=$CURRENT_STAGE
  done
  for dry_stage in \
    START_CMD_VEL_MONITOR VERIFY_CMD_VEL_MONITOR_ALIVE \
    START_PLANAR_TF_BRIDGE VERIFY_PLANAR_TF_BRIDGE_ALIVE \
    START_PROJECTOR VERIFY_PROJECTOR_ALIVE START_RECORDER VERIFY_RECORDER_ALIVE \
    START_BAG_PLAY VERIFY_BAG_PLAY_ALIVE WAIT_CLOCK WAIT_GROUND_ODOM WAIT_PLANAR_TF WAIT_MAP \
    START_NAV2 VERIFY_PLANNER_PROCESS_ALIVE WAIT_PLANNER_NODE_DISCOVERY \
    WAIT_PLANNER_LIFECYCLE_ACTIVE WAIT_COMPUTE_ACTION_READY \
    START_GUARD VERIFY_GOAL_GUARD_ALIVE \
    VERIFY_GOAL_GUARD_NODE_READY VERIFY_NAVIGATE_TO_POSE_ACTION_READY START_EXPLORE \
    WAIT_FRONTIER WAIT_RAW_GOAL WAIT_FORWARDED_GOAL; do
    p13c_stage_event "$REPORT_DIR" "$dry_stage" DRY_RUN "" "no process or DDS probe started" ""
  done
  CURRENT_STAGE=DRY_RUN_COMPLETE
  printf 'overall_result=PASS_P13C_DRY_RUN_CONTROL_FLOW\n' > "$REPORT_DIR/evidence/overall_result.env"
  echo "P13C_DRY_RUN=PASS"
  LAST_COMPLETED_STAGE=DRY_RUN_COMPLETE
  exit 0
fi

"$ROOT/host_runtime/p13q/p13q_wallclock_watchdog.sh" \
  --main-pid "$$" --timeout-sec "$SMOKE_TOTAL_WALL_TIMEOUT_SEC" --report-dir "$REPORT_DIR" \
  --stage-file "$REPORT_DIR/evidence/current_stage.env" --start-epoch "$SMOKE_WALL_START_EPOCH" \
  > "$REPORT_DIR/logs/wallclock_watchdog.log" 2>&1 &
P13Q_WATCHDOG_PID=$!
p13q_update_current_stage "$REPORT_DIR" PROCESS_MANAGER_INITIALIZATION "$$"

p13c_start_event START_RUNTIME_MONITOR runtime_monitor
"$PM" start runtime_monitor "$REPORT_DIR" python3 "$ROOT/host_runtime/p13q/p13q_runtime_monitor.py" \
  --output-env "$REPORT_DIR/evidence/p13q_runtime_metrics.env" >/dev/null
CURRENT_STAGE=VERIFY_RUNTIME_MONITOR_ALIVE
echo "$CURRENT_STAGE"
p13c_verify_role runtime_monitor /p13q_runtime_monitor
LAST_COMPLETED_STAGE=VERIFY_RUNTIME_MONITOR_ALIVE

p13c_start_event START_CMD_VEL_MONITOR cmd_vel_monitor
"$PM" start cmd_vel_monitor "$REPORT_DIR" python3 "$ROOT/host_runtime/p13/tools/p13_cmd_vel_monitor.py" --csv "$REPORT_DIR/evidence/cmd_vel_monitor.csv" --json "$REPORT_DIR/evidence/cmd_vel_monitor.json" >/dev/null
CURRENT_STAGE=VERIFY_CMD_VEL_MONITOR_ALIVE
echo "$CURRENT_STAGE"
p13c_verify_role cmd_vel_monitor /p13_cmd_vel_monitor
LAST_COMPLETED_STAGE=VERIFY_CMD_VEL_MONITOR_ALIVE

p13c_start_event START_PLANAR_TF_BRIDGE planar_tf_bridge
"$PM" start planar_tf_bridge "$REPORT_DIR" python3 "$ROOT/host_runtime/p13c/tools/p13c_planar_tf_bridge.py" --ros-args -r __ns:=/p13c -r __node:=ground_tf_bridge -p use_sim_time:=true >/dev/null
CURRENT_STAGE=VERIFY_PLANAR_TF_BRIDGE_ALIVE
echo "$CURRENT_STAGE"
p13c_verify_role planar_tf_bridge /p13c/ground_tf_bridge
p13c_snapshot_nodes "$REPORT_DIR" tf_bridge
LAST_COMPLETED_STAGE=VERIFY_PLANAR_TF_BRIDGE_ALIVE

p13c_start_event START_PROJECTOR raytrace_projector
"$PM" start raytrace_projector "$REPORT_DIR" ros2 run p12_canonical_map_tools p12_ground_raytrace_projector --ros-args -r __ns:=/p13c -r __node:=raytrace_projector -p use_sim_time:=true -p cloud_topic:=/cloud_registered -p odom_topic:=/ground/odom -p map_topic:=/map -p debug_map_topic:=/p12/map -p map_frame:=map -p resolution:=0.20 -p origin_x:=-28.8 -p origin_y:=-28.8 -p width_m:=54.0 -p height_m:=55.6 -p point_stride:=6 -p max_ray_range:=20.0 -p height_mode:=global -p obstacle_z_min:=0.10 -p obstacle_z_max:=1.80 -p minimum_observations:=2 -p metrics_csv:="$REPORT_DIR/evidence/projector_metrics.csv" >/dev/null
CURRENT_STAGE=VERIFY_PROJECTOR_ALIVE
echo "$CURRENT_STAGE"
p13c_verify_role raytrace_projector /p13c/raytrace_projector
p13c_snapshot_nodes "$REPORT_DIR" projector
LAST_COMPLETED_STAGE=VERIFY_PROJECTOR_ALIVE

p13c_start_event START_RECORDER bag_record
EVIDENCE_BAG_DIR="$ROOT/derived_rosbags/rosbag2_v6_p13c_smoke_evidence_$TS"
"$PM" start bag_record "$REPORT_DIR" ros2 bag record -o "$EVIDENCE_BAG_DIR" /map /p12/map /p12/projection_status /ground/odom /tf /tf_static /p13c/explore/raw_goal /p13c/explore/relocated_goal /p13c/explore/forwarded_goal /p13c/explore/rejected_goal /p13c/explore/path /p13c/planner_paths >/dev/null
CURRENT_STAGE=VERIFY_RECORDER_ALIVE
echo "$CURRENT_STAGE"
p13c_verify_role bag_record
LAST_COMPLETED_STAGE=VERIFY_RECORDER_ALIVE

p13c_start_event START_BAG_PLAY bag_play
"$PM" start bag_play "$REPORT_DIR" ros2 bag play "$FAST_LIVO_BAG" --clock --rate "$RATE" --topics /aft_mapped_to_init /cloud_registered /tf /tf_static /path >/dev/null
CURRENT_STAGE=VERIFY_BAG_PLAY_ALIVE
echo "$CURRENT_STAGE"
p13c_verify_role bag_play
LAST_COMPLETED_STAGE=VERIFY_BAG_PLAY_ALIVE

if [ "$VISUAL" = "1" ]; then
  p13c_start_event START_RVIZ rviz
  if "$PM" start rviz "$REPORT_DIR" rviz2 -d "$ROOT/host_runtime/p13c/rviz/p13c_full_pipeline.rviz" >/dev/null; then
    CURRENT_STAGE=VERIFY_RVIZ_ALIVE
    if p13c_process_alive_gate "$REPORT_DIR" rviz "" > "$REPORT_DIR/evidence/rviz_liveness.txt"; then
      printf 'visual_result=RVIZ_STARTED\n' > "$REPORT_DIR/evidence/visual_result.env"
    else
      printf 'visual_result=RVIZ_START_FAILED\n' > "$REPORT_DIR/evidence/visual_result.env"
      echo "RVIZ_START_FAILED log_path=$REPORT_DIR/logs/rviz.log" >&2
    fi
  else
    printf 'visual_result=RVIZ_START_FAILED\n' > "$REPORT_DIR/evidence/visual_result.env"
  fi
fi

for readiness_stage in WAIT_CLOCK WAIT_GROUND_ODOM WAIT_PLANAR_TF WAIT_MAP; do
  p13c_stage_event "$REPORT_DIR" "$readiness_stage" WAITING "" "combined readiness gate" "$REPORT_DIR/evidence/readiness.json"
done
CURRENT_STAGE=WAIT_CLOCK
if python3 "$ROOT/host_runtime/p13/tools/p13_readiness_gate.py" --timeout 240 --map-topic /map --global-frame map --robot-frame base_footprint --footprint-radius 0.30 --output-json "$REPORT_DIR/evidence/readiness.json"; then
  for readiness_stage in WAIT_CLOCK WAIT_GROUND_ODOM WAIT_PLANAR_TF WAIT_MAP; do
    p13c_stage_event "$REPORT_DIR" "$readiness_stage" PASS "" "readiness gate passed" "$REPORT_DIR/evidence/readiness.json"
  done
else
  readiness_rc=$?
  if grep -q '"clock_received": true' "$REPORT_DIR/evidence/readiness.json"; then
    CURRENT_STAGE=WAIT_MAP
  fi
  FAILURE_CLASS=READINESS_GATE_FAILED
  FAILURE_LOG="$REPORT_DIR/evidence/readiness.json"
  FAILURE_RC=$readiness_rc
  FAILURE_LINE=$LINENO
  FAILURE_COMMAND=p13_readiness_gate.py
  p13c_stage_event "$REPORT_DIR" "$CURRENT_STAGE" FAIL "" "readiness_rc=$readiness_rc" "$FAILURE_LOG"
  printf 'P13C_SMOKE_FAILED_STAGE=%s\nP13C_SMOKE_FAILURE_CLASS=%s\nP13C_SMOKE_FAILURE_LOG=%s\n' "$CURRENT_STAGE" "$FAILURE_CLASS" "$FAILURE_LOG" >&2
  exit "$readiness_rc"
fi
LAST_COMPLETED_STAGE=WAIT_MAP

p13c_start_event START_NAV2 planner_server
cp "$ROOT/host_runtime/p13u/config/p13u_nav2_params.yaml" "$REPORT_DIR/config/p13c_nav2_params.yaml"
"$PM" start planner_server "$REPORT_DIR" ros2 run nav2_planner planner_server --ros-args -r __ns:=/p13c -r __node:=planner_server "${planner_action_remaps[@]}" "${planner_map_remaps[@]}" --params-file "$REPORT_DIR/config/p13c_nav2_params.yaml" >/dev/null
CURRENT_STAGE=VERIFY_PLANNER_SERVER_ALIVE
FAILURE_LOG="$REPORT_DIR/logs/planner_server.log"
if p13c_planner_readiness_gate "$REPORT_DIR" /p13c/planner_server "$FAILURE_LOG"; then
  LAST_COMPLETED_STAGE=WAIT_COMPUTE_ACTION_READY
else
  gate_rc=$?
  p13c_report_planner_gate_failure "$gate_rc"
  exit "$gate_rc"
fi
p13c_snapshot_nodes "$REPORT_DIR" planner
p13c_capture_command_evidence "$REPORT_DIR/evidence/action_list_after_planner.txt" ros2 action list -t
p13c_capture_command_evidence "$REPORT_DIR/evidence/compute_path_global_action_info.txt" ros2 action info "$P13C_GLOBAL_COMPUTE_ACTION"
p13c_capture_command_evidence "$REPORT_DIR/evidence/compute_path_namespaced_action_info.txt" ros2 action info "$P13C_COMPUTE_ACTION"
p13c_capture_command_evidence "$REPORT_DIR/evidence/planner_node_info.txt" ros2 node info /p13c/planner_server
CURRENT_STAGE=WAIT_GLOBAL_COSTMAP_READY
echo "$CURRENT_STAGE"
p13c_stage_event "$REPORT_DIR" "$CURRENT_STAGE" WAITING "" "nested global costmap map contract" "$REPORT_DIR/evidence/costmap_readiness.env"
p13c_capture_command_evidence "$REPORT_DIR/evidence/global_costmap_node_info.txt" ros2 node info /p13c/global_costmap/global_costmap
p13c_capture_command_evidence "$REPORT_DIR/evidence/global_costmap_params.yaml" ros2 param dump /p13c/global_costmap/global_costmap
costmap_timeout=${GLOBAL_COSTMAP_READY_TIMEOUT_SEC:-45}
costmap_lifecycle=$(timeout 5s env ROS2CLI_DISABLE_DAEMON=1 ros2 lifecycle get /p13c/global_costmap/global_costmap 2>&1 || true)
printf '%s\n' "$costmap_lifecycle" > "$REPORT_DIR/evidence/global_costmap_lifecycle.txt"
if printf '%s\n' "$costmap_lifecycle" | grep -Eqi 'active|state id=3' && \
   timeout --signal=INT --kill-after=5s "$((costmap_timeout + 10))s" python3 \
  "$ROOT/host_runtime/p13u/p13u_costmap_readiness.py" --timeout "$costmap_timeout" \
  --output-dir "$REPORT_DIR/evidence" > "$REPORT_DIR/logs/costmap_readiness.log" 2>&1; then
  p13c_stage_event "$REPORT_DIR" "$CURRENT_STAGE" PASS "" "global costmap ready" "$REPORT_DIR/evidence/costmap_readiness.env"
  LAST_COMPLETED_STAGE=WAIT_GLOBAL_COSTMAP_READY
else
  costmap_rc=$?
  costmap_result=$(awk -F= '$1=="result" {print $2; exit}' "$REPORT_DIR/evidence/costmap_readiness.env" 2>/dev/null)
  case "$costmap_result" in
    GLOBAL_COSTMAP_MAP_NOT_RECEIVED) FAILURE_CLASS=BLOCKED_BY_GLOBAL_COSTMAP_MAP_NOT_RECEIVED ;;
    *) FAILURE_CLASS=${costmap_result:-GLOBAL_COSTMAP_READINESS_FAILED} ;;
  esac
  FAILURE_RC=$costmap_rc
  FAILURE_COMMAND=p13u_costmap_readiness.py
  FAILURE_LOG="$REPORT_DIR/evidence/costmap_readiness.env"
  p13c_stage_event "$REPORT_DIR" "$CURRENT_STAGE" FAIL "" "$FAILURE_CLASS" "$FAILURE_LOG"
  printf 'P13C_SMOKE_FAILED_STAGE=%s\nP13C_SMOKE_FAILURE_CLASS=%s\nP13C_SMOKE_FAILURE_LOG=%s\n' \
    "$CURRENT_STAGE" "$FAILURE_CLASS" "$FAILURE_LOG" >&2
  exit "$costmap_rc"
fi
if [ "$P13I_DIAGNOSTIC" = 1 ]; then
  if python3 "$ROOT/host_runtime/p13i/p13i_compute_path_probe.py" --map-topic /map --compute-action "$P13C_COMPUTE_ACTION" --global-frame map --robot-frame base_footprint --output-json "$REPORT_DIR/evidence/compute_path_probe.json" --ros-args -p use_sim_time:=true > "$REPORT_DIR/logs/compute_path_probe.log" 2>&1; then
    printf 'compute_path_probe_rc=0\nMANUAL_COMPUTE_PROBE_NOT_COUNTED_AS_EXPLORE_SUCCESS\n' > "$REPORT_DIR/evidence/compute_path_probe.env"
  else
    compute_probe_rc=$?
    printf 'compute_path_probe_rc=%s\nMANUAL_COMPUTE_PROBE_NOT_COUNTED_AS_EXPLORE_SUCCESS\n' "$compute_probe_rc" > "$REPORT_DIR/evidence/compute_path_probe.env"
  fi
fi

p13c_start_event START_GUARD explore_goal_guard
"$PM" start explore_goal_guard "$REPORT_DIR" python3 "$ROOT/host_runtime/p13/tools/p13_explore_goal_guard.py" --navigate-action "$P13C_NAVIGATE_ACTION" --compute-action "$P13C_COMPUTE_ACTION" --map-topic /map --costmap-topic /p13c/global_costmap/costmap --odom-topic /ground/odom --global-frame map --robot-frame base_footprint --duration 600 --output-dir "$REPORT_DIR/evidence" --ros-args -r __ns:=/p13c -r __node:=explore_goal_guard -p use_sim_time:=true >/dev/null
CURRENT_STAGE=VERIFY_GOAL_GUARD_ALIVE
echo "$CURRENT_STAGE"
p13c_verify_role explore_goal_guard
LAST_COMPLETED_STAGE=VERIFY_GOAL_GUARD_ALIVE

CURRENT_STAGE=VERIFY_GOAL_GUARD_NODE_READY
echo "$CURRENT_STAGE"
FAILURE_LOG="$REPORT_DIR/logs/explore_goal_guard.log"
if p13c_node_ready_gate "$REPORT_DIR" "$CURRENT_STAGE" /p13c/explore_goal_guard "$FAILURE_LOG"; then
  p13c_snapshot_nodes "$REPORT_DIR" guard
  LAST_COMPLETED_STAGE=VERIFY_GOAL_GUARD_NODE_READY
else
  gate_rc=$?
  FAILURE_CLASS=GUARD_NODE_NOT_READY
  FAILURE_RC=$gate_rc
  FAILURE_LINE=$LINENO
  FAILURE_COMMAND=p13c_node_ready_gate
  printf 'P13C_SMOKE_FAILED_STAGE=%s\nP13C_SMOKE_FAILURE_CLASS=%s\nP13C_SMOKE_FAILURE_LOG=%s\n' "$CURRENT_STAGE" "$FAILURE_CLASS" "$FAILURE_LOG" >&2
  exit "$gate_rc"
fi

CURRENT_STAGE=VERIFY_NAVIGATE_TO_POSE_ACTION_READY
echo "$CURRENT_STAGE"
if p13c_action_fqn_contract_gate "$REPORT_DIR" navigate "$P13C_NAVIGATE_ACTION" "$P13C_NAMESPACED_NAVIGATE_ACTION" /p13c/explore_goal_guard "$FAILURE_LOG"; then
  LAST_COMPLETED_STAGE=VERIFY_NAVIGATE_TO_POSE_ACTION_READY
else
  gate_rc=$?
  if [ "$gate_rc" -eq 49 ]; then
    FAILURE_CLASS=BLOCKED_BY_NAVIGATE_ACTION_FQN_MISMATCH
  else
    FAILURE_CLASS=GUARD_ACTION_NOT_READY
  fi
  FAILURE_RC=$gate_rc
  FAILURE_LINE=$LINENO
  FAILURE_COMMAND=p13c_action_ready_gate
  printf 'P13C_SMOKE_FAILED_STAGE=%s\nP13C_SMOKE_FAILURE_CLASS=%s\nP13C_SMOKE_FAILURE_LOG=%s\n' "$CURRENT_STAGE" "$FAILURE_CLASS" "$FAILURE_LOG" >&2
  exit "$gate_rc"
fi

p13c_start_event START_EXPLORE explore_lite
explore_ros_args=(--ros-args -r __ns:=/p13c -r __node:=explore_lite "${explore_action_remaps[@]}" -p use_sim_time:=true -p navigate_action_name:="$P13C_NAVIGATE_ACTION" -p costmap_topic:=/map -p costmap_updates_topic:=/map_updates -p robot_base_frame:=base_footprint -p global_frame:=map -p planner_frequency:=0.2 -p progress_timeout:=60.0 -p visualize:=true -p min_frontier_size:=0.5)
if [ "$P13I_DIAGNOSTIC" = 1 ]; then
  explore_ros_args+=(--log-level debug)
fi
"$PM" start explore_lite "$REPORT_DIR" ros2 run explore_lite explore "${explore_ros_args[@]}" >/dev/null
CURRENT_STAGE=VERIFY_EXPLORE_ALIVE
echo "$CURRENT_STAGE"
p13c_verify_role explore_lite /p13c/explore_lite
p13c_snapshot_nodes "$REPORT_DIR" explore
explore_manifest_row=$(awk -F '\t' '$1=="explore_lite" {print; exit}' "$REPORT_DIR/pids/process_manifest.tsv")
IFS=$'\t' read -r _ explore_wrapper_pid explore_leaf_pid explore_leaf_ticks _ _ explore_leaf_exe _ _ <<< "$explore_manifest_row"
{
  printf 'explore_wrapper_pid=%s\n' "$explore_wrapper_pid"
  printf 'explore_leaf_pid=%s\n' "${explore_leaf_pid:-$explore_wrapper_pid}"
  printf 'explore_leaf_start_ticks=%s\n' "$explore_leaf_ticks"
  printf 'explore_leaf_exe=%s\n' "$explore_leaf_exe"
  printf 'explore_node_found=true\n'
} > "$REPORT_DIR/evidence/explore_process_lifetime.env"
LAST_COMPLETED_STAGE=VERIFY_EXPLORE_ALIVE
CURRENT_STAGE=VERIFY_EXPLORE_NAVIGATE_ACTION_CONTRACT
echo "$CURRENT_STAGE"
if p13q_explore_action_contract_gate "$REPORT_DIR"; then
  sleep "${EXPLORE_ACTION_STABLE_SEC:-3}"
  if ! p13c_process_alive_gate "$REPORT_DIR" explore_lite /p13c/explore_lite \
      > "$REPORT_DIR/evidence/explore_liveness_after_stability.txt"; then
    FAILURE_CLASS=EXPLORE_PROCESS_DIED_AFTER_START
    exit 67
  fi
  printf 'explore_stable_alive_after_3s=true\naction_client_present_after_3s=true\n' \
    >> "$REPORT_DIR/evidence/explore_process_lifetime.env"
  LAST_COMPLETED_STAGE=VERIFY_EXPLORE_NAVIGATE_ACTION_CONTRACT
else
  gate_rc=$?
  FAILURE_CLASS=${P13Q_FAILURE_CLASS:-EXPLORE_ACTION_GRAPH_DISCOVERY_TIMEOUT}
  FAILURE_RC=$gate_rc
  FAILURE_COMMAND=p13q_explore_action_contract_gate
  FAILURE_LOG="$REPORT_DIR/evidence/explore_navigate_runtime_contract.env"
  exit "$gate_rc"
fi
p13c_capture_command_evidence "$REPORT_DIR/evidence/explore_node_info.txt" ros2 node info /p13c/explore_lite
p13c_capture_command_evidence "$REPORT_DIR/evidence/explore_param_list.txt" ros2 param list /p13c/explore_lite
p13c_capture_explore_params
p13c_capture_command_evidence "$REPORT_DIR/evidence/map_topic_info_verbose.txt" ros2 topic info /map -v
p13c_capture_command_evidence "$REPORT_DIR/evidence/map_updates_topic_info_verbose.txt" ros2 topic info /map_updates -v
p13c_capture_command_evidence "$REPORT_DIR/evidence/topic_list_after_explore.txt" ros2 topic list -t
p13c_capture_command_evidence "$REPORT_DIR/evidence/action_list_after_explore.txt" ros2 action list -t
p13c_capture_command_evidence "$REPORT_DIR/evidence/navigate_action_info_after_explore.txt" ros2 action info /navigate_to_pose
p13c_capture_command_evidence "$REPORT_DIR/evidence/compute_action_info_after_explore.txt" ros2 action info "$P13C_COMPUTE_ACTION"
p13c_capture_command_evidence "$REPORT_DIR/evidence/map_to_base_footprint_samples.txt" timeout 8 ros2 run tf2_ros tf2_echo map base_footprint
p13c_capture_command_evidence "$REPORT_DIR/evidence/clock_after_explore_1.txt" timeout 5 ros2 topic echo /clock --once
sleep 1
p13c_capture_command_evidence "$REPORT_DIR/evidence/clock_after_explore_2.txt" timeout 5 ros2 topic echo /clock --once

for observation_stage in WAIT_FRONTIER WAIT_RAW_GOAL WAIT_FORWARDED_GOAL; do
  p13c_stage_event "$REPORT_DIR" "$observation_stage" WAITING "" "smoke observation window" "$REPORT_DIR/evidence"
done
CURRENT_STAGE=EXPLORE_OBSERVATION
OBSERVATION_RC=0
if p13q_observe_explore "$REPORT_DIR"; then
  LAST_COMPLETED_STAGE=WAIT_FORWARDED_GOAL
else
  OBSERVATION_RC=$?
  FAILURE_CLASS=${P13Q_FAILURE_CLASS:-EXPLORE_OBSERVATION_FAILED}
  FAILURE_RC=$OBSERVATION_RC
  FAILURE_COMMAND=p13q_observe_explore
  FAILURE_LOG="$REPORT_DIR/evidence/p13q_runtime_metrics.env"
fi

CURRENT_STAGE=FUNCTIONAL_CLEANUP
if timeout --signal=TERM "${CLEANUP_TIMEOUT_SEC}s" "$PM" stop "$REPORT_DIR"; then
  CLEANUP_COMPLETED=1
else
  cleanup_rc=$?
  FAILURE_CLASS=BLOCKED_BY_CLEANUP
  FAILURE_RC=$cleanup_rc
  exit "$cleanup_rc"
fi
LAST_COMPLETED_STAGE=FUNCTIONAL_CLEANUP
python3 "$ROOT/host_runtime/p13i/tools/p13i_runtime_observability.py" --report-dir "$REPORT_DIR" > "$REPORT_DIR/logs/runtime_observability.log" 2>&1
if [ "$P13I_DIAGNOSTIC" = 1 ]; then
  if python3 "$ROOT/host_runtime/p13i/tools/p13i_offline_frontier_audit.py" --bag "$EVIDENCE_BAG_DIR" --topic /map --readiness-json "$REPORT_DIR/evidence/readiness.json" --output-dir "$REPORT_DIR/evidence" --min-frontier-size 0.5 > "$REPORT_DIR/logs/offline_frontier_audit.log" 2>&1; then
    printf 'offline_frontier_audit_rc=0\n' > "$REPORT_DIR/evidence/offline_frontier_audit.env"
  else
    offline_audit_rc=$?
    printf 'offline_frontier_audit_rc=%s\n' "$offline_audit_rc" > "$REPORT_DIR/evidence/offline_frontier_audit.env"
  fi
fi

CURRENT_STAGE=SUMMARIZATION
FAILURE_LOG="$REPORT_DIR/evidence/smoke_summary.json"
if python3 "$ROOT/host_runtime/p13c/tools/p13c_summarize.py" --report-dir "$REPORT_DIR" --mode smoke; then
  LAST_COMPLETED_STAGE=SUMMARIZATION
else
  summary_rc=$?
  if [ "$OBSERVATION_RC" -eq 0 ]; then
    FAILURE_CLASS=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("failure_class", "FUNCTIONAL_ACCEPTANCE_NOT_MET"))' "$REPORT_DIR/evidence/smoke_summary.json")
    FAILURE_RC=$summary_rc
    FAILURE_LINE=$LINENO
    FAILURE_COMMAND=p13c_summarize.py
  fi
  printf 'P13C_SMOKE_FAILED_STAGE=%s\nP13C_SMOKE_FAILURE_CLASS=%s\nP13C_SMOKE_FAILURE_LOG=%s\n' "$CURRENT_STAGE" "$FAILURE_CLASS" "$FAILURE_LOG" >&2
  if [ "$OBSERVATION_RC" -ne 0 ]; then exit "$OBSERVATION_RC"; fi
  exit "$summary_rc"
fi
if [ "$OBSERVATION_RC" -ne 0 ]; then exit "$OBSERVATION_RC"; fi
