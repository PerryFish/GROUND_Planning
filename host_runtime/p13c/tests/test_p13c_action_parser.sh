#!/usr/bin/env bash
set -uo pipefail

ROOT=${ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)}
TMP=$(mktemp -d "${TMPDIR:-/tmp}/p13c-action-parser-test.XXXXXX")
trap 'rm -rf "$TMP"' EXIT
# shellcheck disable=SC1091
source "$ROOT/host_runtime/p13c/p13c_common.sh"
fail_count=0

record() {
  local name=$1 actual=$2 expected=$3
  if [ "$actual" = "$expected" ]; then
    printf '%s=PASS\n' "$name"
  else
    printf '%s=FAIL\nexpected=%s\nactual=%s\n' "$name" "$expected" "$actual"
    fail_count=$((fail_count + 1))
  fi
}

record TEST_ACTION_INFO_INLINE_COUNT_ZERO "$(printf 'Action: /x\nAction clients: 0\nAction servers: 0\n' | p13c_parse_action_server_count_from_text)" 0
record TEST_ACTION_INFO_INLINE_COUNT_ONE "$(printf 'Action: /x\nAction clients: 0\nAction servers: 1\n' | p13c_parse_action_server_count_from_text)" 1
record TEST_ACTION_INFO_INLINE_COUNT_TWO "$(printf 'Action: /x\nAction clients: 0\nAction servers: 2\n' | p13c_parse_action_server_count_from_text)" 2
record TEST_ACTION_INFO_BLOCK_FORMAT "$(printf 'Action servers:\n  /server_a\n  /server_b\nAction clients:\n' | p13c_parse_action_server_count_from_text)" 2

mkdir -p "$TMP/bin"
cat > "$TMP/bin/ros2" <<'MOCK'
#!/usr/bin/env bash
if [ "${MOCK_ACTION_MODE:-}" = not_found ]; then
  echo 'Action does not exist' >&2
  exit 1
fi
echo 'mock DDS transport failure' >&2
exit 9
MOCK
chmod +x "$TMP/bin/ros2"
PATH="$TMP/bin:$PATH"
export PATH

export MOCK_ACTION_MODE=not_found
if not_found=$(p13c_action_server_count /missing); then not_found_rc=0; else not_found_rc=$?; fi
if [ "$not_found_rc" -eq 0 ] && [ "$not_found" = 0 ]; then result=PASS; else result=FAIL; fail_count=$((fail_count + 1)); fi
printf 'TEST_ACTION_NOT_FOUND=%s\n' "$result"

export MOCK_ACTION_MODE=cli_failure
if p13c_action_server_count /broken > "$TMP/cli.stdout" 2> "$TMP/cli.stderr"; then cli_rc=0; else cli_rc=$?; fi
if [ "$cli_rc" -eq 32 ] && grep -q ROS2_ACTION_INFO_FAILED "$TMP/cli.stderr"; then result=PASS; else result=FAIL; fail_count=$((fail_count + 1)); fi
printf 'TEST_ACTION_INFO_CLI_FAILURE_PRESERVED=%s\n' "$result"

if grep -q 'action_list_after_planner.txt' "$ROOT/host_runtime/p13c/p13c_run_clean_smoke.sh" && \
   grep -q 'explore_runtime_params.txt' "$ROOT/host_runtime/p13c/p13c_run_clean_smoke.sh" && \
   grep -q 'p13c_action_contract.sh' "$ROOT/host_runtime/p13c/p13c_run_clean_smoke.sh" && \
   grep -q 'P13C_COMPUTE_ACTION.*p13c/compute_path_to_pose' "$ROOT/host_runtime/p13c/p13c_action_contract.sh" && \
   grep -q 'planner_action_remaps=()' "$ROOT/host_runtime/p13c/p13c_action_contract.sh" && \
   grep -q 'navigate_to_pose:=' "$ROOT/host_runtime/p13c/p13c_action_contract.sh" && \
   grep -q 'planner_map_remaps=()' "$ROOT/host_runtime/p13c/p13c_action_contract.sh" && \
   grep -q '^"/p13c/global_costmap/global_costmap":' "$ROOT/host_runtime/p13u/config/p13u_nav2_params.yaml" && \
   grep -q 'map_topic: /map' "$ROOT/host_runtime/p13u/config/p13u_nav2_params.yaml"; then
  result=PASS
else
  result=FAIL
  fail_count=$((fail_count + 1))
fi
printf 'TEST_TOPIC_ACTION_EVIDENCE_COMMANDS=%s\n' "$result"

if [ "$fail_count" -ne 0 ]; then
  exit 1
fi
