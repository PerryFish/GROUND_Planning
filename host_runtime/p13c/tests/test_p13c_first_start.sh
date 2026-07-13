#!/usr/bin/env bash
set -uo pipefail

ROOT=${ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)}
TMP=$(mktemp -d "${TMPDIR:-/tmp}/p13c-first-start-test.XXXXXX")
trap 'rm -rf "$TMP"' EXIT
MOCK_BIN="$TMP/bin"
mkdir -p "$MOCK_BIN"

cat > "$MOCK_BIN/ros2" <<'MOCK'
#!/usr/bin/env bash
if [ "${1:-}" = "node" ] && [ "${2:-}" = "list" ]; then
  if [ "${MOCK_NODE_RC:-0}" -ne 0 ]; then
    printf '%s\n' "${MOCK_NODE_ERROR:-mock node list failure}" >&2
    exit "$MOCK_NODE_RC"
  fi
  printf '%s' "${MOCK_NODE_OUTPUT:-}"
  exit 0
fi
if [ "${1:-}" = "action" ] && [ "${2:-}" = "info" ]; then
  if [ "${MOCK_ACTION_RC:-0}" -ne 0 ]; then
    printf '%s\n' "${MOCK_ACTION_ERROR:-Action is not available}" >&2
    exit "$MOCK_ACTION_RC"
  fi
  printf '%s\n' 'Action servers:' "${MOCK_ACTION_SERVERS:-}" 'Action clients:'
  exit 0
fi
if [ "${1:-}" = "daemon" ]; then
  exit 0
fi
printf 'unsupported mock ros2 invocation: %s\n' "$*" >&2
exit 90
MOCK
chmod +x "$MOCK_BIN/ros2"
export PATH="$MOCK_BIN:$PATH"

# shellcheck disable=SC1091
source "$ROOT/host_runtime/p13c/p13c_common.sh"
PM="$ROOT/host_runtime/p13c/p13c_process_manager.sh"
SELECTOR="$ROOT/host_runtime/p13c/p13c_select_isolated_domain.sh"
CLEAN_SMOKE="$ROOT/host_runtime/p13c/p13c_run_clean_smoke.sh"
HEADER=$'role\twrapper_pid\tchild_pid\tprocess_start_ticks\tparent_pid\tfull_cmdline\texecutable\treport_dir\tros_domain_id'
pass_count=0
fail_count=0

record() {
  local name=$1 ok=$2 expected=$3 actual=$4
  if [ "$ok" = "1" ]; then
    printf '%s=PASS\n' "$name"
    pass_count=$((pass_count + 1))
  else
    printf '%s=FAIL\nexpected=%s\nactual=%s\n' "$name" "$expected" "$actual"
    fail_count=$((fail_count + 1))
  fi
}

write_runtime_env() {
  local state_dir=$1 domain=$2
  mkdir -p "$state_dir"
  cat > "$state_dir/runtime.env" <<EOF
ROOT=$ROOT
ROS_DOMAIN_ID=$domain
ROS_LOCALHOST_ONLY=1
RMW_IMPLEMENTATION=rmw_fastrtps_cpp
FASTDDS_BUILTIN_TRANSPORTS=UDPv4
FASTRTPS_DEFAULT_PROFILES_FILE=$ROOT/config/p13_fastdds_udp_only.xml
FAST_LIVO_BAG=$ROOT/derived_rosbags/mock
SOURCE_BAG=$ROOT/mock_source
FAST_LIVO_WS=$ROOT/fast_livo_reprocess_ws
MERGE_WS=$ROOT/merge_mapping_ws
EXPLORE_WS=$ROOT/p10_explore_ws
EOF
}

export MOCK_NODE_RC=0 MOCK_NODE_OUTPUT=
empty_report="$TMP/empty_graph"
if empty_result=$(p13c_duplicate_probe "$empty_report") && [ "$empty_result" = "0 0" ]; then ok=1; else ok=0; fi
record TEST_EMPTY_ROS_GRAPH "$ok" "0 0" "${empty_result:-command_failed}"

export MOCK_NODE_OUTPUT='/other_project/node'
other_report="$TMP/non_p13c"
if other_result=$(p13c_duplicate_probe "$other_report") && [ "$other_result" = "0 0" ]; then ok=1; else ok=0; fi
record TEST_NON_P13C_NODE_IGNORED "$ok" "0 0" "${other_result:-command_failed}"

export MOCK_NODE_OUTPUT='/p13c/planner_server'
single_report="$TMP/single"
if single_result=$(p13c_duplicate_probe "$single_report") && [ "$single_result" = "1 0" ]; then ok=1; else ok=0; fi
record TEST_SINGLE_P13C_NODE_COUNT "$ok" "1 0" "${single_result:-command_failed}"

export MOCK_NODE_OUTPUT=$'/p13c/planner_server\n/p13c/planner_server\n'
duplicate_report="$TMP/duplicate"
if duplicate_result=$(p13c_duplicate_probe "$duplicate_report") && [ "$duplicate_result" = "2 1" ]; then ok=1; else ok=0; fi
record TEST_DUPLICATE_P13C_NODE_DETECTED "$ok" "2 1" "${duplicate_result:-command_failed}"

export MOCK_NODE_RC=7 MOCK_NODE_ERROR='mock DDS socket failure'
failure_report="$TMP/node_failure"
if p13c_node_list_checked "$failure_report" > "$TMP/node_failure.stdout" 2> "$TMP/node_failure.stderr"; then
  failure_rc=0
else
  failure_rc=$?
fi
if [ "$failure_rc" -eq 31 ] && grep -q '^ros2_node_list_rc=7$' "$failure_report/evidence/duplicate_graph.env"; then ok=1; else ok=0; fi
record TEST_ROS2_NODE_LIST_FAILURE_PRESERVED "$ok" "helper_rc=31 evidence_rc=7" "helper_rc=$failure_rc evidence=$(tr '\n' ' ' < "$failure_report/evidence/duplicate_graph.env")"

export MOCK_ACTION_RC=1 MOCK_ACTION_ERROR='Action is not available yet'
if action_unavailable=$(p13c_action_server_count /mock_action) && [ "$action_unavailable" = 0 ]; then action_unavailable_ok=1; else action_unavailable_ok=0; fi
export MOCK_ACTION_RC=9 MOCK_ACTION_ERROR='mock DDS transport failure'
if p13c_action_server_count /mock_action > "$TMP/action_failure.out" 2> "$TMP/action_failure.err"; then action_failure_rc=0; else action_failure_rc=$?; fi
export MOCK_ACTION_RC=0 MOCK_ACTION_SERVERS='  /mock_server'
if action_count=$(p13c_action_server_count /mock_action) && [ "$action_count" = 1 ]; then action_count_ok=1; else action_count_ok=0; fi
if zero_count=$(printf '%s' '' | p13c_count_critical_nodes_from_text) && [ "$zero_count" = 0 ] && [ "$action_unavailable_ok" = 1 ] && [ "$action_failure_rc" -eq 32 ] && [ "$action_count_ok" = 1 ]; then ok=1; else ok=0; fi
record TEST_ZERO_MATCH_NOT_FATAL "$ok" "count=0 action=unavailable/fatal-32/server-1" "count=${zero_count:-failed} unavailable=$action_unavailable_ok fatal_rc=$action_failure_rc server=$action_count_ok"

no_manifest="$TMP/no_manifest"
if no_manifest_output=$("$PM" stop "$no_manifest" 2>&1) && grep -q NO_MANIFEST_CLEAN_STATE <<< "$no_manifest_output"; then ok=1; else ok=0; fi
record TEST_NO_MANIFEST_CLEAN_STATE "$ok" "rc=0 NO_MANIFEST_CLEAN_STATE" "${no_manifest_output:-command_failed}"

empty_manifest="$TMP/empty_manifest"
mkdir -p "$empty_manifest/pids"
: > "$empty_manifest/pids/process_manifest.tsv"
if empty_manifest_output=$("$PM" stop "$empty_manifest" 2>&1) && grep -q EMPTY_MANIFEST_CLEAN_STATE <<< "$empty_manifest_output"; then ok=1; else ok=0; fi
record TEST_EMPTY_MANIFEST_CLEAN_STATE "$ok" "rc=0 EMPTY_MANIFEST_CLEAN_STATE" "${empty_manifest_output:-command_failed}"

header_manifest="$TMP/header_manifest"
mkdir -p "$header_manifest/pids"
printf '%s\n' "$HEADER" > "$header_manifest/pids/process_manifest.tsv"
if header_output=$("$PM" stop "$header_manifest" 2>&1) && grep -q HEADER_ONLY_MANIFEST_CLEAN_STATE <<< "$header_output"; then ok=1; else ok=0; fi
record TEST_HEADER_ONLY_MANIFEST "$ok" "rc=0 HEADER_ONLY_MANIFEST_CLEAN_STATE" "${header_output:-command_failed}"

stale_manifest="$TMP/stale_manifest"
mkdir -p "$stale_manifest/pids"
printf '%s\n' "$HEADER" > "$stale_manifest/pids/process_manifest.tsv"
printf 'planner_server\t999999\t\t1\t1\t/bin/false --mock\t/bin/false\t%s\t192\n' "$stale_manifest" >> "$stale_manifest/pids/process_manifest.tsv"
if stale_output=$(ROS_DOMAIN_ID=192 "$PM" stop "$stale_manifest" 2>&1) && grep -q '^STALE role=planner_server pid=999999' <<< "$stale_output"; then ok=1; else ok=0; fi
record TEST_STALE_PID_SAFE "$ok" "rc=0 STALE" "${stale_output:-command_failed}"

export MOCK_NODE_RC=0 MOCK_NODE_OUTPUT='/unrelated/node'
reuse_state="$TMP/reuse_state"
write_runtime_env "$reuse_state" 192
if ROOT="$ROOT" P13C_STATE_DIR="$reuse_state" RUNTIME_ENV="$reuse_state/runtime.env" "$SELECTOR" > "$TMP/reuse.out" 2> "$TMP/reuse.err" && grep -q '^domain_selection_result=REUSED_EXISTING_DOMAIN$' "$reuse_state/domain_selection.env" && grep -q '^selected_ros_domain_id=192$' "$reuse_state/domain_selection.env"; then ok=1; else ok=0; fi
record TEST_RUNTIME_DOMAIN_REUSED "$ok" "REUSED_EXISTING_DOMAIN domain=192" "$(tr '\n' ' ' < "$reuse_state/domain_selection.env" 2>/dev/null)"

force_state="$TMP/force_state"
write_runtime_env "$force_state" 192
if ROOT="$ROOT" P13C_STATE_DIR="$force_state" RUNTIME_ENV="$force_state/runtime.env" FORCE_NEW_DOMAIN=1 "$SELECTOR" > "$TMP/force.out" 2> "$TMP/force.err" && grep -q '^domain_selection_result=SELECTED_NEW_DOMAIN$' "$force_state/domain_selection.env" && ! grep -q '^selected_ros_domain_id=192$' "$force_state/domain_selection.env"; then ok=1; else ok=0; fi
record TEST_FORCE_NEW_DOMAIN "$ok" "SELECTED_NEW_DOMAIN not 192" "$(tr '\n' ' ' < "$force_state/domain_selection.env" 2>/dev/null)"

trap_report="$TMP/trap_report"
export MOCK_NODE_RC=0 MOCK_NODE_OUTPUT=
if DRY_RUN=1 P13C_TEST_FAIL_STAGE=AFTER_DUPLICATE_PROBE REPORT_DIR="$trap_report" REPORT_ROOT="$TMP/trap_root" bash "$CLEAN_SMOKE" > "$TMP/trap.out" 2>&1; then
  trap_rc=0
else
  trap_rc=$?
fi
if [ "$trap_rc" -eq 1 ] && grep -q '^main_flow_exit_code=1$' "$trap_report/evidence/exit_status.env" && grep -q '^exit_stage=TEST_FAILURE_AFTER_DUPLICATE_PROBE$' "$trap_report/evidence/exit_status.env" && grep -q '^failure_command=false$' "$trap_report/evidence/exit_status.env"; then ok=1; else ok=0; fi
record TEST_EXIT_TRAP_PRESERVES_ROOT_CAUSE "$ok" "rc=1 stage and false command recorded" "rc=$trap_rc $(tr '\n' ' ' < "$trap_report/evidence/exit_status.env" 2>/dev/null)"

dry_report="$TMP/dry_report"
if DRY_RUN=1 REPORT_DIR="$dry_report" REPORT_ROOT="$TMP/dry_root" bash "$CLEAN_SMOKE" > "$TMP/dry.out" 2>&1 && grep -q '^INITIAL_ROS_GRAPH_CLEAN$' "$TMP/dry.out" && grep -q '^STARTING_CMD_VEL_MONITOR_DRY_RUN$' "$TMP/dry.out" && grep -q '^P13C_DRY_RUN=PASS$' "$TMP/dry.out" && grep -q '^overall_result=PASS_P13C_DRY_RUN_CONTROL_FLOW$' "$dry_report/evidence/overall_result.env"; then ok=1; else ok=0; fi
record TEST_DRY_RUN_PASSES_DUPLICATE_PROBE "$ok" "dry-run reaches all control-flow markers" "$(tr '\n' ' ' < "$TMP/dry.out" 2>/dev/null)"

printf 'mock_test_pass_count=%s\nmock_test_fail_count=%s\n' "$pass_count" "$fail_count"
if [ "$fail_count" -ne 0 ]; then
  exit 1
fi
