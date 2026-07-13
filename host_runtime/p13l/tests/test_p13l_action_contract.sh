#!/usr/bin/env bash
set -uo pipefail

ROOT=${ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)}
TMP=$(mktemp -d "${TMPDIR:-/tmp}/p13l-action-contract-test.XXXXXX")
trap 'rm -rf "$TMP"' EXIT
unset P13C_COMPUTE_ACTION P13C_NAVIGATE_ACTION
# shellcheck disable=SC1091
source "$ROOT/host_runtime/p13c/p13c_common.sh"
# shellcheck disable=SC1091
source "$ROOT/host_runtime/p13c/p13c_runtime_gate.sh"
# shellcheck disable=SC1091
source "$ROOT/host_runtime/p13c/p13c_action_contract.sh"

fail_count=0
record() {
  local name=$1 ok=$2 detail=${3:-}
  if [ "$ok" = 1 ]; then
    printf '%s=PASS\n' "$name"
  else
    printf '%s=FAIL detail=%s\n' "$name" "$detail"
    fail_count=$((fail_count + 1))
  fi
}

[ "$P13C_COMPUTE_ACTION" = /p13c/compute_path_to_pose ] && p13c_validate_action_contract_values && ok=1 || ok=0
record TEST_CANONICAL_COMPUTE_ACTION_NAMESPACED "$ok" "$P13C_COMPUTE_ACTION"
[ "$P13C_NAVIGATE_ACTION" = /navigate_to_pose ] && ok=1 || ok=0
record TEST_CANONICAL_NAVIGATE_ACTION_GLOBAL "$ok" "$P13C_NAVIGATE_ACTION"
[ "${#planner_action_remaps[@]}" -eq 0 ] && ok=1 || ok=0
record TEST_PLANNER_GLOBAL_REMAP_REMOVED "$ok" "${planner_action_remaps[*]-}"
grep -Fq 'p13c_planner_readiness_gate' "$ROOT/host_runtime/p13c/p13c_run_clean_smoke.sh" && \
  grep -Fq 'p13c_compute_action_contract_gate' "$ROOT/host_runtime/p13c/p13c_runtime_gate.sh" && ok=1 || ok=0
record TEST_PLANNER_NAMESPACED_NATIVE_ACTION_USED "$ok"
grep -Fq -- '--compute-action "$P13C_COMPUTE_ACTION"' "$ROOT/host_runtime/p13c/p13c_run_clean_smoke.sh" && ok=1 || ok=0
record TEST_GUARD_COMPUTE_CLIENT_NAMESPACED "$ok"
grep -Fq -- '--navigate-action "$P13C_NAVIGATE_ACTION"' "$ROOT/host_runtime/p13c/p13c_run_clean_smoke.sh" && ok=1 || ok=0
record TEST_GUARD_NAVIGATE_SERVER_GLOBAL "$ok"
[[ " $(printf '%s ' "${explore_action_remaps[@]}")" == *' -r navigate_to_pose:=/navigate_to_pose '* ]] && ok=1 || ok=0
record TEST_EXPLORE_NAVIGATE_CLIENT_GLOBAL "$ok"

for spec in \
  "TEST_SMOKE_USES_SHARED_CONTRACT:$ROOT/host_runtime/p13c/p13c_run_clean_smoke.sh" \
  "TEST_FULL_USES_SHARED_CONTRACT:$ROOT/host_runtime/p13c/p13c_run_full_derived.sh" \
  "TEST_RAW_USES_SHARED_CONTRACT:$ROOT/host_runtime/p13c/p13c_run_raw_end_to_end.sh"; do
  name=${spec%%:*}; file=${spec#*:}
  grep -Fq 'p13c_action_contract.sh' "$file" && ok=1 || ok=0
  record "$name" "$ok" "$file"
done

grep -Fq 'expected_compute_action=%s' "$ROOT/host_runtime/p13c/p13c_action_contract.sh" && \
  grep -Fq 'P13C_COMPUTE_ACTION' "$ROOT/host_runtime/p13c/p13c_action_contract.sh" && ok=1 || ok=0
record TEST_READINESS_EXPECTS_NAMESPACED_COMPUTE "$ok"

mkdir -p "$TMP/bin" "$TMP/pass/evidence" "$TMP/duplicate/evidence"
p13c_stage_timeline_init "$TMP/pass"
p13c_stage_timeline_init "$TMP/duplicate"
cat > "$TMP/bin/ros2" <<'MOCK'
#!/usr/bin/env bash
action=${3:-}
if [ "${1:-} ${2:-}" = "action info" ]; then
  count=0
  if [ "$action" = /p13c/compute_path_to_pose ]; then count=1; fi
  if [ "$action" = /compute_path_to_pose ] && [ "${MOCK_GLOBAL_SERVER:-0}" = 1 ]; then count=1; fi
  printf 'Action: %s\nAction clients: 0\nAction servers: %s\n' "$action" "$count"
  if [ "$count" -eq 1 ]; then printf '    /p13c/planner_server\n'; fi
  exit 0
elif [ "${1:-} ${2:-}" = "action list" ]; then
  printf '/p13c/compute_path_to_pose [nav2_msgs/action/ComputePathToPose]\n'
elif [ "${1:-} ${2:-}" = "node info" ]; then
  printf '/p13c/planner_server\n'
else
  exit 3
fi
MOCK
chmod +x "$TMP/bin/ros2"
PATH="$TMP/bin:$PATH"; export PATH
CURRENT_STAGE=VERIFY_COMPUTE_PATH_TO_POSE_ACTION_READY
P13C_ACTION_READY_ATTEMPTS=1
MOCK_GLOBAL_SERVER=0; export MOCK_GLOBAL_SERVER
if p13c_compute_action_contract_gate "$TMP/pass" /p13c/planner_server "$TMP/planner.log" >/dev/null 2>&1; then pass_rc=0; else pass_rc=$?; fi
[ "$pass_rc" -eq 0 ] && grep -q '^global_alternative_server_count=0$' "$TMP/pass/evidence/planner_action_contract.env" && ok=1 || ok=0
record TEST_GLOBAL_COMPUTE_NOT_REQUIRED "$ok" "rc=$pass_rc"

MOCK_GLOBAL_SERVER=1; export MOCK_GLOBAL_SERVER
if p13c_compute_action_contract_gate "$TMP/duplicate" /p13c/planner_server "$TMP/planner.log" >/dev/null 2>&1; then duplicate_rc=0; else duplicate_rc=$?; fi
[ "$duplicate_rc" -eq 54 ] && grep -q '^contract_result=DUPLICATE_COMPUTE_ACTION_CONTRACT$' "$TMP/duplicate/evidence/planner_action_contract.env" && ok=1 || ok=0
record TEST_DUPLICATE_COMPUTE_SERVERS_REJECTED "$ok" "rc=$duplicate_rc"

grep -Fq 'default="/p13c/compute_path_to_pose"' "$ROOT/host_runtime/p13i/p13i_compute_path_probe.py" && \
  grep -Fq '"--compute-action", "--action-name"' "$ROOT/host_runtime/p13i/p13i_compute_path_probe.py" && ok=1 || ok=0
record TEST_COMPUTE_PROBE_DEFAULT_NAMESPACED "$ok"

if [ "$fail_count" -ne 0 ]; then exit 1; fi
