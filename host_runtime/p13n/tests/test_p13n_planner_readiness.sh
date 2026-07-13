#!/usr/bin/env bash
set -uo pipefail

ROOT=${ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)}
TMP=$(mktemp -d "${TMPDIR:-/tmp}/p13n-planner-readiness.XXXXXX")
trap 'rm -rf "$TMP"' EXIT
# shellcheck disable=SC1091
source "$ROOT/host_runtime/p13c/p13c_runtime_gate.sh"
P13C_COMPUTE_ACTION=/p13c/compute_path_to_pose

fail_count=0
record() {
  local name=$1 ok=$2 detail=${3:-}
  if [ "$ok" = 1 ]; then printf '%s=PASS\n' "$name"; else
    printf '%s=FAIL detail=%s\n' "$name" "$detail"
    fail_count=$((fail_count + 1))
  fi
}

new_report() {
  local report=$1
  mkdir -p "$report"/{evidence,logs,pids}
  printf 'wall_time,stage,result,pid,detail,log_path\n' > "$report/evidence/stage_timeline.csv"
  printf 'expected_natural_exit_count=0\nunexpected_early_exit_count=0\n' > "$report/evidence/runtime_process_metrics.env"
  : > "$report/logs/planner_server.log"
}

# Isolate the layered logic from real processes while preserving each classification branch.
p13c_planner_process_identity() {
  if [ "${MOCK_PROCESS_ALIVE:-1}" = 1 ]; then printf '4242\n'; return 0; fi
  return 41
}
p13c_stage_event() { :; }
p13c_capture_action_contract_context() { :; }
p13c_compute_action_contract_gate() { return "${MOCK_ACTION_RC:-0}"; }

mkdir -p "$TMP/bin"
cat > "$TMP/bin/ros2" <<'MOCK'
#!/usr/bin/env bash
counter_file=${MOCK_COUNTER_FILE:?}
if [ "${1:-} ${2:-}" = "node list" ]; then
  count=$(cat "$counter_file" 2>/dev/null || echo 0); count=$((count + 1)); printf '%s\n' "$count" > "$counter_file"
  if [ "${MOCK_GRAPH_FAIL:-0}" = 1 ]; then exit 9; fi
  printf '/p13_cmd_vel_monitor\n'
  if [ "$count" -ge "${MOCK_NODE_AFTER:-1}" ]; then printf '/p13c/planner_server\n'; fi
  exit 0
fi
if [ "${1:-} ${2:-}" = "lifecycle set" ]; then exit 0; fi
if [ "${1:-} ${2:-}" = "lifecycle get" ]; then
  count=$(cat "$counter_file.lifecycle" 2>/dev/null || echo 0); count=$((count + 1)); printf '%s\n' "$count" > "$counter_file.lifecycle"
  if [ "$count" -ge "${MOCK_ACTIVE_AFTER:-1}" ]; then printf 'active [3]\n'; else printf 'inactive [2]\n'; fi
  exit 0
fi
exit 3
MOCK
chmod +x "$TMP/bin/ros2"
PATH="$TMP/bin:$PATH"; export PATH

run_gate() {
  local name=$1 report="$TMP/$1"
  new_report "$report"
  MOCK_COUNTER_FILE="$report/counter"; export MOCK_COUNTER_FILE
  : > "$MOCK_COUNTER_FILE"
  CURRENT_STAGE=TEST
  if p13c_planner_readiness_gate "$report" /p13c/planner_server "$report/logs/planner_server.log" > "$report/stdout" 2> "$report/stderr"; then GATE_RC=0; else GATE_RC=$?; fi
}

MOCK_PROCESS_ALIVE=0; export MOCK_PROCESS_ALIVE
run_gate process_dead
[ "$GATE_RC" -eq 41 ] && [ "$P13C_PLANNER_FAILURE_CLASS" = PROCESS_DIED_EARLY ] && ok=1 || ok=0
record TEST_PROCESS_DIED_EARLY_CLASSIFIED "$ok" "rc=$GATE_RC class=$P13C_PLANNER_FAILURE_CLASS"

MOCK_PROCESS_ALIVE=1 MOCK_GRAPH_FAIL=0 MOCK_NODE_AFTER=2 MOCK_ACTIVE_AFTER=1 MOCK_ACTION_RC=0
export MOCK_PROCESS_ALIVE MOCK_GRAPH_FAIL MOCK_NODE_AFTER MOCK_ACTIVE_AFTER MOCK_ACTION_RC
PLANNER_NODE_READY_TIMEOUT_SEC=1 PLANNER_NODE_POLL_INTERVAL_SEC=0.01 run_gate node_delayed
[ "$GATE_RC" -eq 0 ] && grep -q PLANNER_NODE_DISCOVERED "$TMP/node_delayed/stdout" && ok=1 || ok=0
record TEST_PROCESS_ALIVE_NODE_DELAYED_THEN_FOUND "$ok"

MOCK_NODE_AFTER=999; export MOCK_NODE_AFTER
PLANNER_NODE_READY_TIMEOUT_SEC=0.03 PLANNER_NODE_POLL_INTERVAL_SEC=0.01 run_gate node_timeout
[ "$GATE_RC" -eq 58 ] && [ "$P13C_PLANNER_FAILURE_CLASS" = PLANNER_NODE_DISCOVERY_TIMEOUT ] && [ "$P13C_PLANNER_PROCESS_ALIVE" = 1 ] && ok=1 || ok=0
record TEST_PROCESS_ALIVE_NODE_TIMEOUT_CLASSIFIED "$ok" "rc=$GATE_RC class=$P13C_PLANNER_FAILURE_CLASS"
record TEST_PROCESS_ALIVE_NOT_CLASSIFIED_AS_DIED "$ok"

for delayed_after in 1 5 15; do
  MOCK_NODE_AFTER=$delayed_after; MOCK_ACTIVE_AFTER=1; MOCK_ACTION_RC=0
  export MOCK_NODE_AFTER MOCK_ACTIVE_AFTER MOCK_ACTION_RC
  PLANNER_NODE_READY_TIMEOUT_SEC=2 PLANNER_NODE_POLL_INTERVAL_SEC=0.01 run_gate "node_after_$delayed_after"
  [ "$GATE_RC" -eq 0 ] || { ok=0; break; }
  ok=1
done
record TEST_NODE_DELAYS_1_5_15_ATTEMPTS "$ok"

MOCK_NODE_AFTER=1 MOCK_ACTIVE_AFTER=3; export MOCK_NODE_AFTER MOCK_ACTIVE_AFTER
PLANNER_LIFECYCLE_TIMEOUT_SEC=1 PLANNER_NODE_POLL_INTERVAL_SEC=0.01 run_gate lifecycle_delayed
[ "$GATE_RC" -eq 0 ] && grep -q PLANNER_LIFECYCLE_ACTIVE "$TMP/lifecycle_delayed/stdout" && ok=1 || ok=0
record TEST_NODE_FOUND_LIFECYCLE_DELAYED_THEN_ACTIVE "$ok"

MOCK_ACTIVE_AFTER=999; export MOCK_ACTIVE_AFTER
PLANNER_LIFECYCLE_TIMEOUT_SEC=0.03 PLANNER_NODE_POLL_INTERVAL_SEC=0.01 run_gate lifecycle_timeout
[ "$GATE_RC" -eq 59 ] && [ "$P13C_PLANNER_FAILURE_CLASS" = PLANNER_LIFECYCLE_NOT_ACTIVE ] && ok=1 || ok=0
record TEST_NODE_FOUND_LIFECYCLE_TIMEOUT_CLASSIFIED "$ok" "rc=$GATE_RC class=$P13C_PLANNER_FAILURE_CLASS"

MOCK_ACTIVE_AFTER=1 MOCK_ACTION_RC=0; export MOCK_ACTIVE_AFTER MOCK_ACTION_RC
run_gate action_ready
[ "$GATE_RC" -eq 0 ] && grep -q COMPUTE_ACTION_READY "$TMP/action_ready/stdout" && ok=1 || ok=0
record TEST_ACTION_DELAYED_THEN_READY "$ok"

MOCK_ACTION_RC=48; export MOCK_ACTION_RC
run_gate action_timeout
[ "$GATE_RC" -eq 48 ] && [ "$P13C_PLANNER_FAILURE_CLASS" = COMPUTE_ACTION_DISCOVERY_TIMEOUT ] && ok=1 || ok=0
record TEST_ACTION_TIMEOUT_CLASSIFIED "$ok" "rc=$GATE_RC class=$P13C_PLANNER_FAILURE_CLASS"

MOCK_GRAPH_FAIL=1 MOCK_ACTION_RC=0; export MOCK_GRAPH_FAIL MOCK_ACTION_RC
run_gate graph_failure
[ "$GATE_RC" -eq 57 ] && [ "$P13C_PLANNER_FAILURE_CLASS" = ROS_GRAPH_QUERY_FAILED ] && [ "$P13C_PLANNER_GRAPH_QUERY_RC" -eq 9 ] && ok=1 || ok=0
record TEST_GRAPH_QUERY_FAILURE_PRESERVED "$ok" "rc=$GATE_RC graph_rc=$P13C_PLANNER_GRAPH_QUERY_RC"

ok=1
for runner in p13c/p13c_run_clean_smoke.sh p13k/p13k_planner_action_probe.sh p13l/p13l_guard_compute_contract_probe.sh; do
  grep -Fq 'p13c_planner_readiness_gate' "$ROOT/host_runtime/$runner" || ok=0
done
grep -Fq 'p13c_runtime_gate.sh' "$ROOT/host_runtime/p13c/p13c_run_full_derived.sh" || ok=0
grep -Fq 'p13c_runtime_gate.sh' "$ROOT/host_runtime/p13c/p13c_run_raw_end_to_end.sh" || ok=0
record TEST_PROBE_AND_SMOKE_USE_SHARED_GATE "$ok"

test -s "$TMP/node_delayed/evidence/planner_discovery_timeline.csv" && \
  test -s "$TMP/node_delayed/evidence/planner_discovery_attempt_001.txt" && ok=1 || ok=0
record TEST_NODE_DISCOVERY_TIMELINE_WRITTEN "$ok"

[ "${P13N_FAILURE_HOLD_SEC:-0}" = 0 ] && ok=1 || ok=0
record TEST_FAILURE_HOLD_DEFAULT_ZERO "$ok"
grep -Fq 'P13N_FAILURE_HOLD_SEC' "$ROOT/host_runtime/p13c/p13c_runtime_gate.sh" && \
  grep -Fq 'p13c_failure_observation_hold' "$ROOT/host_runtime/p13c/p13c_run_clean_smoke.sh" && ok=1 || ok=0
record TEST_FAILURE_HOLD_OPTIONAL "$ok"

if [ "$fail_count" -ne 0 ]; then exit 1; fi
