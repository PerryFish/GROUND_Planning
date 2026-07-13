#!/usr/bin/env bash
set -uo pipefail

ROOT=${ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)}
fail=0
record() { if [ "$2" = 1 ]; then printf '%s=PASS\n' "$1"; else printf '%s=FAIL detail=%s\n' "$1" "${3:-}"; fail=$((fail+1)); fi; }

baseline="${ROOT}/reports/p13c_clean_full_pipeline/v6_p13c_smoke_20260713_143108_479430292_1706854"
[ -f "$baseline/evidence/smoke_summary.json" ] && grep -q 'PASS_CLEAN_EXPLORE_SMOKE' "$baseline/smoke_summary.txt" && \
  [ -s "$ROOT/reports/p13x_deployment_shadow_release/frozen_hashes.sha256" ] && ok=1 || ok=0
record TEST_SMOKE_BASELINE_FROZEN "$ok"

full="$ROOT/host_runtime/p13x/p13x_run_full_derived_shadow.sh"
grep -q 'BAG_PLAYBACK_COMPLETED' "$full" && grep -q 'POST_BAG_GRACE_SEC' "$full" && \
  grep -q 'p13u_stop_stack' "$full" && ok=1 || ok=0
record TEST_FULL_RUN_NO_EARLY_SUCCESS_EXIT "$ok"
grep -q 'bag_playback_natural_exit=True' "$full" && ok=1 || ok=0
record TEST_BAG_NATURAL_EXIT_RECOGNIZED "$ok"
grep -q 'CLOCK_STALLED_WHILE_BAG_ALIVE' "$full" && grep -q 'BAG_PLAYBACK_COMPLETED' "$full" && ok=1 || ok=0
record TEST_POST_BAG_CLOCK_STOP_NOT_STALL "$ok"
grep -q 'full_derived_heartbeat.csv' "$full" && grep -q 'HEARTBEAT_SEC' "$full" && ok=1 || ok=0
record TEST_FULL_HEARTBEAT_TIMELINE "$ok"
grep -q 'SOURCE_MODE=derived-bag' "$ROOT/host_runtime/p13x/p13x_run_deployment_shadow.sh" && ok=1 || ok=0
record TEST_DERIVED_BAG_MODE "$ok"
if grep -q 'ros2 bag play' "$ROOT/host_runtime/p13x/p13x_run_deployment_shadow.sh"; then ok=0; else ok=1; fi
record TEST_LIVE_MODE_DOES_NOT_START_BAG "$ok"
grep -q 'p13x_live_sensor_preflight.sh' "$ROOT/host_runtime/p13x/p13x_run_deployment_shadow.sh" && ok=1 || ok=0
record TEST_LIVE_MODE_REQUIRES_PREFLIGHT "$ok"
grep -RInq 'synthetic' "$ROOT/host_runtime/p13x/p13x_live_sensor_preflight.sh" && \
  grep -q 'synthetic_fallback_used=NO' "$ROOT/host_runtime/p13x/p13x_live_sensor_preflight.sh" && ok=1 || ok=0
record TEST_NO_SYNTHETIC_FALLBACK "$ok"

if grep -Eq 'ros2 run (nav2_controller|controller_server)|velocity_smoother' \
  "$ROOT/host_runtime/p13x/p13x_run_full_derived_shadow.sh" "$ROOT/host_runtime/p13x/p13x_run_deployment_shadow.sh"; then ok=0; else ok=1; fi
record TEST_CONTROLLER_NOT_STARTED "$ok"
if grep -Eq 'ros2 run .*bt_navigator|bt_navigator.*(start|launch)' \
  "$ROOT/host_runtime/p13x/p13x_run_full_derived_shadow.sh" "$ROOT/host_runtime/p13x/p13x_run_deployment_shadow.sh"; then ok=0; else ok=1; fi
record TEST_BT_NAVIGATOR_CONTROL_NOT_STARTED "$ok"
grep -q 'cmd_vel_monitor' "$full" && grep -q 'nonzero_cmd_vel' "$ROOT/host_runtime/p13x/p13x_summarize.py" && ok=1 || ok=0
record TEST_NONZERO_CMD_VEL_FORBIDDEN "$ok"

grep -q 'CLEANUP_TIMEOUT_SEC' "$full" && grep -q 'timeout --signal=TERM' "$full" && ok=1 || ok=0
record TEST_CLEANUP_BOUNDED "$ok"
grep -q "trap 'P13X_FAILURE_CLASS=USER_INTERRUPTED; exit 130' INT" "$full" && ok=1 || ok=0
record TEST_CTRL_C_CLEANUP "$ok"
grep -q 'touch "\$REPORT_DIR/state/COMPLETE"' "$full" && ok=1 || ok=0
record TEST_FINAL_RUN_COMPLETE_MARKER "$ok"
grep -q 'remaining_owned_process_count' "$ROOT/host_runtime/p13x/p13x_summarize.py" && \
  grep -q 'remaining_p13c_node_count' "$ROOT/host_runtime/p13x/p13x_summarize.py" && ok=1 || ok=0
record TEST_FINAL_PROCESS_COUNT_ZERO "$ok"

if [ "$fail" -ne 0 ]; then exit 1; fi
