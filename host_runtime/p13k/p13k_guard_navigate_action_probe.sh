#!/usr/bin/env bash
set -euo pipefail

ROOT=${ROOT:-/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping}
PM="$ROOT/host_runtime/p13c/p13c_process_manager.sh"
REPORT_ROOT=${REPORT_ROOT:-$ROOT/reports/p13k_guard_action_probes}

# shellcheck disable=SC1091
source "$ROOT/host_runtime/p13c/p13c_env.sh"
# shellcheck disable=SC1091
source "$ROOT/host_runtime/p13c/p13c_common.sh"
# shellcheck disable=SC1091
source "$ROOT/host_runtime/p13c/p13c_runtime_gate.sh"
# shellcheck disable=SC1091
source "$ROOT/host_runtime/p13c/p13c_action_contract.sh"
p13c_validate_action_contract_values

REPORT_DIR=$(p13c_allocate_report_dir "$REPORT_ROOT" p13k_guard_action_probe)
mkdir -p "$REPORT_DIR"/{logs,evidence,pids}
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
  printf 'GUARD_PROBE_REFUSED_RESIDUAL_GRAPH critical=%s duplicate=%s\n' "$critical_count" "$duplicate_count" >&2
  exit 2
fi
p13c_stale_planner_precheck "$REPORT_DIR" || exit $?

CURRENT_STAGE=START_CMD_VEL_MONITOR
"$PM" start cmd_vel_monitor "$REPORT_DIR" python3 "$ROOT/host_runtime/p13/tools/p13_cmd_vel_monitor.py" \
  --csv "$REPORT_DIR/evidence/cmd_vel_monitor.csv" \
  --json "$REPORT_DIR/evidence/cmd_vel_monitor.json" >/dev/null
CURRENT_STAGE=VERIFY_CMD_VEL_MONITOR_ALIVE
p13c_process_alive_gate "$REPORT_DIR" cmd_vel_monitor /p13_cmd_vel_monitor >/dev/null

CURRENT_STAGE=START_GUARD
"$PM" start explore_goal_guard "$REPORT_DIR" python3 "$ROOT/host_runtime/p13/tools/p13_explore_goal_guard.py" \
  --navigate-action "$P13C_NAVIGATE_ACTION" --compute-action "$P13C_COMPUTE_ACTION" \
  --map-topic /map --costmap-topic /p13c/global_costmap/costmap --odom-topic /ground/odom \
  --global-frame map --robot-frame base_footprint --robot-radius 0.30 \
  --maximum-relocation-radius 2.0 --minimum-goal-hold-time 5.0 --planner-timeout 10.0 \
  --duration 60 --output-dir "$REPORT_DIR/evidence" --ros-args \
  -r __ns:=/p13c -r __node:=explore_goal_guard -p use_sim_time:=true >/dev/null
CURRENT_STAGE=VERIFY_GOAL_GUARD_ALIVE
p13c_process_alive_gate "$REPORT_DIR" explore_goal_guard >/dev/null
CURRENT_STAGE=VERIFY_GOAL_GUARD_NODE_READY
p13c_node_ready_gate "$REPORT_DIR" "$CURRENT_STAGE" /p13c/explore_goal_guard "$REPORT_DIR/logs/explore_goal_guard.log"

CURRENT_STAGE=VERIFY_NAVIGATE_TO_POSE_ACTION_READY
P13C_ACTION_READY_ATTEMPTS=${P13C_ACTION_READY_ATTEMPTS:-40}
if p13c_action_fqn_contract_gate "$REPORT_DIR" navigate "$P13C_NAVIGATE_ACTION" \
  "$P13C_NAMESPACED_NAVIGATE_ACTION" /p13c/explore_goal_guard "$REPORT_DIR/logs/explore_goal_guard.log"; then
  :
else
  probe_rc=$?
  printf 'GUARD_NAVIGATE_ACTION_CONTRACT_FAILED\n' >&2
  exit "$probe_rc"
fi
p13c_capture_command_evidence "$REPORT_DIR/evidence/guard_node_info.txt" ros2 node info /p13c/explore_goal_guard
if ! grep -Eq '^[[:space:]]*/p13c/compute_path_to_pose([[:space:]]|:|$)' "$REPORT_DIR/evidence/guard_node_info.txt"; then
  printf 'GUARD_COMPUTE_ACTION_CLIENT_NOT_NAMESPACED\n' >&2
  exit 52
fi

"$PM" stop "$REPORT_DIR"
cleanup_done=1
nonzero_count=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("nonzero_cmd_vel_total_count", -1))' "$REPORT_DIR/evidence/cmd_vel_monitor.json")
if [ "$nonzero_count" -ne 0 ]; then
  printf 'FAIL_UNEXPECTED_CONTROL_OUTPUT count=%s\n' "$nonzero_count" >&2
  exit 51
fi

printf 'global_navigate_action_server_count=1\n' > "$REPORT_DIR/evidence/probe_result.env"
printf 'namespaced_navigate_action_server_count=0\n' >> "$REPORT_DIR/evidence/probe_result.env"
printf 'guard_compute_action_client=/p13c/compute_path_to_pose\nnonzero_cmd_vel_count=0\nresult=PASS\n' >> "$REPORT_DIR/evidence/probe_result.env"
printf 'P13K_GUARD_NAVIGATE_ACTION_PROBE=PASS\nprobe_report=%s\n' "$REPORT_DIR"
