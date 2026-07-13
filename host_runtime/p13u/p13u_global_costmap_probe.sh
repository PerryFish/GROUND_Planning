#!/usr/bin/env bash
set -euo pipefail

ROOT=${ROOT:-/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping}
REPORT_ROOT=${REPORT_ROOT:-$ROOT/reports/p13u_global_costmap_probes}
# shellcheck disable=SC1091
source "$ROOT/host_runtime/p13u/p13u_probe_common.sh"

cleanup_done=0
cleanup() {
  local original_rc=$? cleanup_rc=0
  trap - EXIT INT TERM
  if [ "$cleanup_done" != 1 ] && [ -n "${REPORT_DIR:-}" ]; then
    p13u_stop_stack || cleanup_rc=$?
  fi
  [ -n "${REPORT_DIR:-}" ] && printf 'probe_exit_code=%s\ncleanup_exit_code=%s\n' "$original_rc" "$cleanup_rc" \
    > "$REPORT_DIR/evidence/probe_exit_status.env"
  exit "$original_rc"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

p13u_initialize_probe "$REPORT_ROOT" p13u_global_costmap_probe
p13u_start_planner_stack
p13u_wait_costmap_ready

no_map_before=$(grep -c "Can't update static costmap layer, no map received" "$REPORT_DIR/logs/planner_server.log" || true)
oob_before=$(grep -c 'Robot is out of bounds of the costmap' "$REPORT_DIR/logs/planner_server.log" || true)
sleep 10
no_map_after=$(grep -c "Can't update static costmap layer, no map received" "$REPORT_DIR/logs/planner_server.log" || true)
oob_after=$(grep -c 'Robot is out of bounds of the costmap' "$REPORT_DIR/logs/planner_server.log" || true)
{
  printf 'no_map_warning_before=%s\nno_map_warning_after=%s\n' "$no_map_before" "$no_map_after"
  printf 'out_of_bounds_warning_before=%s\nout_of_bounds_warning_after=%s\n' "$oob_before" "$oob_after"
} > "$REPORT_DIR/evidence/costmap_warning_stability.env"
if [ "$no_map_after" -ne "$no_map_before" ] || [ "$oob_after" -ne "$oob_before" ]; then
  printf 'GLOBAL_COSTMAP_WARNINGS_NOT_STABLE\n' >&2
  exit 78
fi

p13u_stop_stack
cleanup_done=1
nonzero_count=$(p13u_nonzero_cmd_vel_count)
[ "$nonzero_count" -eq 0 ] || exit 51
printf 'probe_result=PASS\nnonzero_cmd_vel_count=0\n' > "$REPORT_DIR/evidence/probe_result.env"
printf 'P13U_GLOBAL_COSTMAP_PROBE=PASS\nprobe_report=%s\n' "$REPORT_DIR"
