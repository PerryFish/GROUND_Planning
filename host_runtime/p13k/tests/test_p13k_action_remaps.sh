#!/usr/bin/env bash
set -uo pipefail

ROOT=${ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)}
TMP=$(mktemp -d "${TMPDIR:-/tmp}/p13k-action-remap-test.XXXXXX")
trap 'rm -rf "$TMP"' EXIT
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

planner_joined=$(printf '%s ' "${planner_action_remaps[@]}")
explore_joined=$(printf '%s ' "${explore_action_remaps[@]}")
[[ "${#planner_action_remaps[@]}" -eq 0 ]] && ok=1 || ok=0
record TEST_PLANNER_COMPUTE_REMAP_SUPERSEDED_BY_NATIVE_CONTRACT "$ok" "$planner_joined"
[[ " $planner_joined" != *' -r /p13c/compute_path_to_pose:=/compute_path_to_pose '* ]] && ok=1 || ok=0
record TEST_PLANNER_OLD_ABSOLUTE_SOURCE_REMAP_REMOVED "$ok" "$planner_joined"
[[ " $explore_joined" == *' -r navigate_to_pose:=/navigate_to_pose '* ]] && ok=1 || ok=0
record TEST_EXPLORE_RELATIVE_SOURCE_REMAP_PRESENT "$ok" "$explore_joined"
[[ " $explore_joined" != *' -r /p13c/navigate_to_pose:=/navigate_to_pose '* ]] && ok=1 || ok=0
record TEST_EXPLORE_OLD_ABSOLUTE_SOURCE_REMAP_REMOVED "$ok" "$explore_joined"

guard="$ROOT/host_runtime/p13/tools/p13_explore_goal_guard.py"
grep -Fq 'default="/p13c/compute_path_to_pose"' "$guard" && ok=1 || ok=0
record TEST_GUARD_COMPUTE_ACTION_NAMESPACED_ABSOLUTE "$ok" "$guard"
grep -Fq 'default="/navigate_to_pose"' "$guard" && ok=1 || ok=0
record TEST_GUARD_NAVIGATE_ACTION_ABSOLUTE "$ok" "$guard"

for spec in \
  "TEST_SMOKE_USES_SHARED_ACTION_CONTRACT:$ROOT/host_runtime/p13c/p13c_run_clean_smoke.sh" \
  "TEST_FULL_USES_SHARED_ACTION_CONTRACT:$ROOT/host_runtime/p13c/p13c_run_full_derived.sh" \
  "TEST_RAW_USES_SHARED_ACTION_CONTRACT:$ROOT/host_runtime/p13c/p13c_run_raw_end_to_end.sh"; do
  name=${spec%%:*}
  file=${spec#*:}
  grep -Fq 'p13c_action_contract.sh' "$file" && ok=1 || ok=0
  record "$name" "$ok" "$file"
done

record TEST_HUMBLE_ACTION_INFO_ZERO_SERVER \
  "$([ "$(printf 'Action: /x\nAction clients: 0\nAction servers: 0\n' | p13c_parse_action_server_count_from_text)" = 0 ] && echo 1 || echo 0)"
record TEST_HUMBLE_ACTION_INFO_ONE_SERVER \
  "$([ "$(printf 'Action: /x\nAction clients: 0\nAction servers: 1\n    /p13c/planner_server\n' | p13c_parse_action_server_count_from_text)" = 1 ] && echo 1 || echo 0)"

mkdir -p "$TMP/bin" "$TMP/report/evidence"
p13c_stage_timeline_init "$TMP/report"
cat > "$TMP/bin/ros2" <<'MOCK'
#!/usr/bin/env bash
if [ "${1:-} ${2:-} ${3:-}" = "action info /compute_path_to_pose" ]; then
  printf 'Action: /compute_path_to_pose\nAction clients: 0\nAction servers: 0\n'
elif [ "${1:-} ${2:-} ${3:-}" = "action info /p13c/compute_path_to_pose" ]; then
  printf 'Action: /p13c/compute_path_to_pose\nAction clients: 0\nAction servers: 1\n    /p13c/planner_server\n'
elif [ "${1:-} ${2:-}" = "action list" ]; then
  printf '/p13c/compute_path_to_pose [nav2_msgs/action/ComputePathToPose]\n'
elif [ "${1:-} ${2:-}" = "node info" ]; then
  printf '/p13c/planner_server\n'
else
  exit 3
fi
MOCK
chmod +x "$TMP/bin/ros2"
PATH="$TMP/bin:$PATH"
export PATH
CURRENT_STAGE=VERIFY_COMPUTE_PATH_TO_POSE_ACTION_READY
P13C_ACTION_READY_ATTEMPTS=1
if p13c_compute_action_contract_gate "$TMP/report" /p13c/planner_server "$TMP/planner.log" >/dev/null 2>&1; then
  gate_rc=0
else
  gate_rc=$?
fi
[ "$gate_rc" -eq 0 ] && grep -q '^contract_result=PASS$' "$TMP/report/evidence/planner_action_contract.env" && ok=1 || ok=0
record TEST_NAMESPACED_ACTION_ACCEPTED_AS_CANONICAL "$ok" "rc=$gate_rc"

if [ "$fail_count" -ne 0 ]; then
  exit 1
fi
