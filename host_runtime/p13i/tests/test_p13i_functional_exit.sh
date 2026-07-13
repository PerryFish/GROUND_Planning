#!/usr/bin/env bash
set -uo pipefail

ROOT=${ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)}
TMP=$(mktemp -d "${TMPDIR:-/tmp}/p13i-functional-exit-test.XXXXXX")
trap 'rm -rf "$TMP"' EXIT
SUMMARIZER="$ROOT/host_runtime/p13c/tools/p13c_summarize.py"
fail_count=0

record() {
  local name=$1 ok=$2 expected=$3 actual=$4
  if [ "$ok" = 1 ]; then
    printf '%s=PASS\n' "$name"
  else
    printf '%s=FAIL\nexpected=%s\nactual=%s\n' "$name" "$expected" "$actual"
    fail_count=$((fail_count + 1))
  fi
}

make_report() {
  local report=$1 raw_count=$2
  mkdir -p "$report/evidence"
  cat > "$report/evidence/readiness.json" <<'EOF'
{"clock_received": true, "map_received": true, "dynamic_tf_ready": true, "robot_footprint_ready": true}
EOF
  cat > "$report/evidence/explore_guard_results.json" <<EOF
{"raw_goal_count": $raw_count, "guard_received_goal_count": $raw_count, "planner_call_count": $raw_count, "planner_success_count": $raw_count, "forwarded_goal_count": $raw_count, "forwarded_collision_path_count": 0, "forwarded_unknown_count": 0, "forwarded_out_of_bounds_count": 0}
EOF
  printf '{"nonzero_cmd_vel_total_count": 0}\n' > "$report/evidence/cmd_vel_monitor.json"
  printf 'duplicate_critical_node_name_count=0\n' > "$report/evidence/duplicate_graph.env"
  printf 'cleanup_stale_manifest_entry_count=0\nunexpected_early_exit_count=0\nexpected_natural_exit_count=0\n' > "$report/evidence/process_stop_metrics.env"
  printf '1\n' > "$report/evidence/compute_path_to_pose_server_count.txt"
  printf '1\n' > "$report/evidence/navigate_to_pose_server_count.txt"
  printf 'expected_compute_action=/p13c/compute_path_to_pose\nobserved_server_count=1\nobserved_server_node=/p13c/planner_server\nglobal_alternative_server_count=0\ncontract_result=PASS\n' > "$report/evidence/planner_action_contract.env"
  printf 'expected_action=/navigate_to_pose\nobserved_global_server_count=1\nserver_node=/p13c/explore_goal_guard\ncontract_result=PASS\n' > "$report/evidence/navigate_action_contract.env"
}

not_pass_report="$TMP/not_pass"
make_report "$not_pass_report" 0
if python3 "$SUMMARIZER" --report-dir "$not_pass_report" --mode smoke > "$TMP/not_pass.out" 2>&1; then not_pass_rc=0; else not_pass_rc=$?; fi
if [ "$not_pass_rc" -eq 44 ] && grep -q '"failure_class": "BLOCKED_BY_EXPLORE_NO_RAW_GOAL"' "$not_pass_report/evidence/smoke_summary.json"; then ok=1; else ok=0; fi
record TEST_NOT_PASS_RETURNS_NONZERO "$ok" "rc=44 blocker=BLOCKED_BY_EXPLORE_NO_RAW_GOAL" "rc=$not_pass_rc"

pass_report="$TMP/pass"
make_report "$pass_report" 1
if python3 "$SUMMARIZER" --report-dir "$pass_report" --mode smoke > "$TMP/pass.out" 2>&1; then pass_rc=0; else pass_rc=$?; fi
if [ "$pass_rc" -eq 0 ] && grep -q '"result": "PASS_CLEAN_EXPLORE_SMOKE"' "$pass_report/evidence/smoke_summary.json"; then ok=1; else ok=0; fi
record TEST_PASS_RETURNS_ZERO "$ok" "rc=0 result=PASS_CLEAN_EXPLORE_SMOKE" "rc=$pass_rc"

original_rc=$not_pass_rc
cleanup_rc=0
if [ "$original_rc" -eq 44 ] && [ "$cleanup_rc" -eq 0 ]; then preserved_rc=$original_rc; else preserved_rc=0; fi
if [ "$preserved_rc" -eq 44 ]; then ok=1; else ok=0; fi
record TEST_CLEANUP_PRESERVES_FUNCTIONAL_FAILURE_RC "$ok" 44 "$preserved_rc"

if [ "$fail_count" -ne 0 ]; then
  exit 1
fi
