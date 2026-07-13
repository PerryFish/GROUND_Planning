#!/usr/bin/env bash
set -euo pipefail

ROOT=${ROOT:-/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping}
PM="$ROOT/host_runtime/p13c/p13c_process_manager.sh"
REPORT_ROOT=${REPORT_ROOT:-$ROOT/reports/p13l_guard_compute_contract_probes}
RATE=${RATE:-0.5}

# shellcheck disable=SC1091
source "$ROOT/host_runtime/p13c/p13c_env.sh"
# shellcheck disable=SC1091
source "$ROOT/host_runtime/p13c/p13c_common.sh"
# shellcheck disable=SC1091
source "$ROOT/host_runtime/p13c/p13c_runtime_gate.sh"
# shellcheck disable=SC1091
source "$ROOT/host_runtime/p13c/p13c_action_contract.sh"
p13c_validate_action_contract_values

REPORT_DIR=$(p13c_allocate_report_dir "$REPORT_ROOT" p13l_guard_compute_contract_probe)
mkdir -p "$REPORT_DIR"/{logs,evidence,config,pids}
printf '%s\n' "$REPORT_DIR" > "$REPORT_ROOT/LATEST_REPORT_PATH.txt"
printf 'role\twrapper_pid\tchild_pid\tprocess_start_ticks\tparent_pid\tfull_cmdline\texecutable\treport_dir\tros_domain_id\n' > "$REPORT_DIR/pids/process_manifest.tsv"
printf 'expected_natural_exit_count=0\nunexpected_early_exit_count=0\n' > "$REPORT_DIR/evidence/runtime_process_metrics.env"
p13c_stage_timeline_init "$REPORT_DIR"

cleanup_done=0
cleanup() {
  local original_rc=$? cleanup_rc=0
  trap - EXIT INT TERM
  if [ "$cleanup_done" != 1 ]; then
    "$PM" stop "$REPORT_DIR" || cleanup_rc=$?
  fi
  printf 'probe_exit_code=%s\ncleanup_exit_code=%s\n' "$original_rc" "$cleanup_rc" > "$REPORT_DIR/evidence/probe_exit_status.env"
  exit "$original_rc"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

if duplicate_result=$(p13c_duplicate_probe "$REPORT_DIR"); then
  read -r critical_count duplicate_count <<< "$duplicate_result"
else
  exit $?
fi
if [ "$critical_count" -ne 0 ] || [ "$duplicate_count" -ne 0 ]; then
  printf 'P13L_PROBE_REFUSED_RESIDUAL_GRAPH critical=%s duplicate=%s\n' "$critical_count" "$duplicate_count" >&2
  exit 2
fi
p13c_stale_planner_precheck "$REPORT_DIR" || exit $?

CURRENT_STAGE=START_CMD_VEL_MONITOR
"$PM" start cmd_vel_monitor "$REPORT_DIR" python3 "$ROOT/host_runtime/p13/tools/p13_cmd_vel_monitor.py" \
  --csv "$REPORT_DIR/evidence/cmd_vel_monitor.csv" --json "$REPORT_DIR/evidence/cmd_vel_monitor.json" >/dev/null
CURRENT_STAGE=VERIFY_CMD_VEL_MONITOR_ALIVE
p13c_process_alive_gate "$REPORT_DIR" cmd_vel_monitor /p13_cmd_vel_monitor >/dev/null

CURRENT_STAGE=START_PLANAR_TF_BRIDGE
"$PM" start planar_tf_bridge "$REPORT_DIR" python3 "$ROOT/host_runtime/p13c/tools/p13c_planar_tf_bridge.py" \
  --ros-args -r __ns:=/p13c -r __node:=ground_tf_bridge -p use_sim_time:=true >/dev/null
CURRENT_STAGE=VERIFY_PLANAR_TF_BRIDGE_ALIVE
p13c_process_alive_gate "$REPORT_DIR" planar_tf_bridge /p13c/ground_tf_bridge >/dev/null

CURRENT_STAGE=START_PROJECTOR
"$PM" start raytrace_projector "$REPORT_DIR" ros2 run p12_canonical_map_tools p12_ground_raytrace_projector \
  --ros-args -r __ns:=/p13c -r __node:=raytrace_projector \
  -p use_sim_time:=true -p cloud_topic:=/cloud_registered -p odom_topic:=/ground/odom \
  -p map_topic:=/map -p debug_map_topic:=/p12/map -p map_frame:=map -p resolution:=0.20 \
  -p origin_x:=-28.8 -p origin_y:=-28.8 -p width_m:=54.0 -p height_m:=55.6 \
  -p point_stride:=6 -p max_ray_range:=20.0 -p height_mode:=global \
  -p obstacle_z_min:=0.10 -p obstacle_z_max:=1.80 -p minimum_observations:=2 \
  -p metrics_csv:="$REPORT_DIR/evidence/projector_metrics.csv" >/dev/null
CURRENT_STAGE=VERIFY_PROJECTOR_ALIVE
p13c_process_alive_gate "$REPORT_DIR" raytrace_projector /p13c/raytrace_projector >/dev/null

CURRENT_STAGE=START_BAG_PLAY
"$PM" start bag_play "$REPORT_DIR" ros2 bag play "$FAST_LIVO_BAG" --clock --rate "$RATE" \
  --topics /aft_mapped_to_init /cloud_registered /tf /tf_static /path >/dev/null
CURRENT_STAGE=VERIFY_BAG_PLAY_ALIVE
p13c_process_alive_gate "$REPORT_DIR" bag_play >/dev/null

CURRENT_STAGE=WAIT_MAP
python3 "$ROOT/host_runtime/p13/tools/p13_readiness_gate.py" --timeout 240 --map-topic /map \
  --global-frame map --robot-frame base_footprint --footprint-radius 0.30 \
  --output-json "$REPORT_DIR/evidence/readiness.json"

cp "$ROOT/host_runtime/p13u/config/p13u_nav2_params.yaml" \
  "$REPORT_DIR/config/p13l_nav2_params.yaml"
CURRENT_STAGE=START_NAV2
"$PM" start planner_server "$REPORT_DIR" ros2 run nav2_planner planner_server --ros-args \
  -r __ns:=/p13c -r __node:=planner_server "${planner_action_remaps[@]}" "${planner_map_remaps[@]}" \
  --params-file "$REPORT_DIR/config/p13l_nav2_params.yaml" >/dev/null
CURRENT_STAGE=VERIFY_PLANNER_SERVER_ALIVE
if p13c_planner_readiness_gate "$REPORT_DIR" /p13c/planner_server "$REPORT_DIR/logs/planner_server.log"; then :; else
  probe_rc=$?
  printf 'PLANNER_READINESS_FAILED class=%s rc=%s\n' "${P13C_PLANNER_FAILURE_CLASS:-UNKNOWN}" "$probe_rc" >&2
  p13c_failure_observation_hold "$REPORT_DIR"
  exit "$probe_rc"
fi

CURRENT_STAGE=START_GUARD
"$PM" start explore_goal_guard "$REPORT_DIR" python3 "$ROOT/host_runtime/p13/tools/p13_explore_goal_guard.py" \
  --navigate-action "$P13C_NAVIGATE_ACTION" --compute-action "$P13C_COMPUTE_ACTION" \
  --map-topic /map --costmap-topic /p13c/global_costmap/costmap --odom-topic /ground/odom \
  --global-frame map --robot-frame base_footprint --robot-radius 0.30 \
  --maximum-relocation-radius 2.0 --minimum-goal-hold-time 5.0 --planner-timeout 10.0 \
  --duration 120 --output-dir "$REPORT_DIR/evidence" --ros-args \
  -r __ns:=/p13c -r __node:=explore_goal_guard -p use_sim_time:=true >/dev/null
CURRENT_STAGE=VERIFY_GOAL_GUARD_ALIVE
p13c_process_alive_gate "$REPORT_DIR" explore_goal_guard >/dev/null
CURRENT_STAGE=VERIFY_GOAL_GUARD_NODE_READY
p13c_node_ready_gate "$REPORT_DIR" "$CURRENT_STAGE" /p13c/explore_goal_guard "$REPORT_DIR/logs/explore_goal_guard.log"
CURRENT_STAGE=VERIFY_NAVIGATE_TO_POSE_ACTION_READY
if p13c_action_fqn_contract_gate "$REPORT_DIR" navigate "$P13C_NAVIGATE_ACTION" \
  "$P13C_NAMESPACED_NAVIGATE_ACTION" /p13c/explore_goal_guard "$REPORT_DIR/logs/explore_goal_guard.log"; then :; else
  exit $?
fi

p13c_capture_command_evidence "$REPORT_DIR/evidence/guard_node_info.txt" ros2 node info /p13c/explore_goal_guard
if ! grep -Eq '^[[:space:]]*/p13c/compute_path_to_pose([[:space:]]|:|$)' "$REPORT_DIR/evidence/guard_node_info.txt"; then
  printf 'GUARD_COMPUTE_CLIENT_NOT_NAMESPACED\n' >&2
  exit 52
fi
if compute_count=$(p13c_action_server_count "$P13C_COMPUTE_ACTION" "$REPORT_DIR/evidence" namespaced_compute_after_guard); then :; else exit $?; fi
client_count=$(p13c_parse_action_client_count_from_text < "$REPORT_DIR/evidence/namespaced_compute_after_guard_action_info.txt")
if [ "$compute_count" -ne 1 ]; then
  printf 'PLANNER_COMPUTE_SERVER_COUNT_INVALID count=%s\n' "$compute_count" >&2
  exit 53
fi
if [ "$client_count" -lt 1 ]; then
  printf 'GUARD_COMPUTE_CLIENT_NOT_DISCOVERED count=%s\n' "$client_count" >&2
  exit 52
fi

"$PM" stop "$REPORT_DIR"
cleanup_done=1
nonzero_count=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("nonzero_cmd_vel_total_count", -1))' "$REPORT_DIR/evidence/cmd_vel_monitor.json")
if [ "$nonzero_count" -ne 0 ]; then
  printf 'FAIL_UNEXPECTED_CONTROL_OUTPUT count=%s\n' "$nonzero_count" >&2
  exit 51
fi

{
  printf 'planner_compute_server_count=%s\n' "$compute_count"
  printf 'guard_compute_client_count=%s\n' "$client_count"
  printf 'guard_navigate_server_count=1\n'
  printf 'nonzero_cmd_vel_count=0\nresult=PASS\n'
} > "$REPORT_DIR/evidence/probe_result.env"
printf 'P13L_GUARD_COMPUTE_CONTRACT_PROBE=PASS\nprobe_report=%s\n' "$REPORT_DIR"
