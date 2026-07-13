#!/usr/bin/env bash
set -euo pipefail

ROOT=${ROOT:-/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping}
PM="$ROOT/host_runtime/p13c/p13c_process_manager.sh"
REPORT_DIR=$(mktemp -d "${TMPDIR:-/tmp}/p13c-guard-start-probe.XXXXXX")
mkdir -p "$REPORT_DIR"/{logs,evidence,pids}

# shellcheck disable=SC1091
source "$ROOT/host_runtime/p13c/p13c_env.sh"
# shellcheck disable=SC1091
source "$ROOT/host_runtime/p13c/p13c_common.sh"
# shellcheck disable=SC1091
source "$ROOT/host_runtime/p13c/p13c_runtime_gate.sh"
# shellcheck disable=SC1091
source "$ROOT/host_runtime/p13c/p13c_action_contract.sh"
p13c_validate_action_contract_values

cleanup() {
  trap - EXIT INT TERM
  if "$PM" stop "$REPORT_DIR"; then
    :
  else
    cleanup_rc=$?
    printf 'GUARD_PROBE_CLEANUP_FAILED rc=%s\n' "$cleanup_rc" >&2
  fi
}
trap cleanup EXIT INT TERM

printf 'role\twrapper_pid\tchild_pid\tprocess_start_ticks\tparent_pid\tfull_cmdline\texecutable\treport_dir\tros_domain_id\n' > "$REPORT_DIR/pids/process_manifest.tsv"
printf 'expected_natural_exit_count=0\nunexpected_early_exit_count=0\n' > "$REPORT_DIR/evidence/runtime_process_metrics.env"
p13c_stage_timeline_init "$REPORT_DIR"

"$PM" start explore_goal_guard "$REPORT_DIR" \
  python3 "$ROOT/host_runtime/p13/tools/p13_explore_goal_guard.py" \
  --navigate-action "$P13C_NAVIGATE_ACTION" \
  --compute-action "$P13C_COMPUTE_ACTION" \
  --map-topic /map \
  --costmap-topic /p13c/global_costmap/costmap \
  --odom-topic /ground/odom \
  --global-frame map \
  --robot-frame base_footprint \
  --robot-radius 0.30 \
  --maximum-relocation-radius 2.0 \
  --minimum-goal-hold-time 5.0 \
  --planner-timeout 10.0 \
  --duration 30 \
  --output-dir "$REPORT_DIR/evidence" \
  --ros-args \
  -r __ns:=/p13c \
  -r __node:=explore_goal_guard \
  -p use_sim_time:=true >/dev/null

CURRENT_STAGE=VERIFY_GOAL_GUARD_ALIVE
P13C_LIVENESS_WAIT_SEC=1 p13c_process_alive_gate "$REPORT_DIR" explore_goal_guard "" >/dev/null
CURRENT_STAGE=VERIFY_GOAL_GUARD_NODE_READY
P13C_NODE_READY_ATTEMPTS=20 p13c_node_ready_gate "$REPORT_DIR" "$CURRENT_STAGE" /p13c/explore_goal_guard "$REPORT_DIR/logs/explore_goal_guard.log"
printf 'TEST_GUARD_NODE_START_PROBE=PASS\n'
CURRENT_STAGE=VERIFY_NAVIGATE_TO_POSE_ACTION_READY
P13C_ACTION_READY_ATTEMPTS=20 p13c_action_ready_gate "$REPORT_DIR" "$CURRENT_STAGE" /navigate_to_pose 1 "$REPORT_DIR/logs/explore_goal_guard.log"
printf 'TEST_GUARD_ACTION_START_PROBE=PASS\n'
printf 'guard_probe_report=%s\n' "$REPORT_DIR"
