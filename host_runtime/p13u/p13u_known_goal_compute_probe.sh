#!/usr/bin/env bash
set -euo pipefail

ROOT=${ROOT:-/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping}
REPORT_ROOT=${REPORT_ROOT:-$ROOT/reports/p13u_known_goal_probes}
GLOBAL_REPORT_ROOT=${GLOBAL_REPORT_ROOT:-$ROOT/reports/p13u_global_costmap_probes}
# shellcheck disable=SC1091
source "$ROOT/host_runtime/p13u/p13u_probe_common.sh"

latest_global=$(<"$GLOBAL_REPORT_ROOT/LATEST_REPORT_PATH.txt")
if ! grep -q '^probe_result=PASS$' "$latest_global/evidence/probe_result.env"; then
  printf 'GLOBAL_COSTMAP_PROBE_PASS_REQUIRED\n' >&2
  exit 79
fi

cleanup_done=0
cleanup() {
  local original_rc=$? cleanup_rc=0
  trap - EXIT INT TERM
  if [ "$cleanup_done" != 1 ] && [ -n "${REPORT_DIR:-}" ]; then p13u_stop_stack || cleanup_rc=$?; fi
  [ -n "${REPORT_DIR:-}" ] && printf 'probe_exit_code=%s\ncleanup_exit_code=%s\n' "$original_rc" "$cleanup_rc" \
    > "$REPORT_DIR/evidence/probe_exit_status.env"
  exit "$original_rc"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

p13u_initialize_probe "$REPORT_ROOT" p13u_known_goal_probe
p13u_start_planner_stack
p13u_wait_costmap_ready
timeout --signal=INT --kill-after=5s 45s python3 "$ROOT/host_runtime/p13u/p13u_known_goal_compute.py" \
  --compute-action "$P13C_COMPUTE_ACTION" --output-json "$REPORT_DIR/evidence/known_goal_compute.json" \
  > "$REPORT_DIR/logs/known_goal_compute.log" 2>&1

p13u_stop_stack
cleanup_done=1
nonzero_count=$(p13u_nonzero_cmd_vel_count)
[ "$nonzero_count" -eq 0 ] || exit 51
printf 'probe_result=PASS\nnonzero_cmd_vel_count=0\nMANUAL_COMPUTE_PROBE_NOT_COUNTED_AS_EXPLORE_SUCCESS\n' \
  > "$REPORT_DIR/evidence/probe_result.env"
printf 'P13U_KNOWN_GOAL_COMPUTE_PROBE=PASS\nprobe_report=%s\n' "$REPORT_DIR"
