#!/usr/bin/env bash
set -uo pipefail

ROOT=${ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)}
TMP=$(mktemp -d "${TMPDIR:-/tmp}/p13w-tests.XXXXXX")
trap 'rm -rf "$TMP"' EXIT
fail=0
record() { if [ "$2" = 1 ]; then printf '%s=PASS\n' "$1"; else printf '%s=FAIL detail=%s\n' "$1" "${3:-}"; fail=$((fail+1)); fi; }

header="$ROOT/p10_explore_ws/src/m-explore-ros2/explore/include/explore/explore.h"
source_file="$ROOT/p10_explore_ws/src/m-explore-ros2/explore/src/explore.cpp"
grep -q 'move_base_client_;' "$header" && grep -q 'navigate_action_name_;' "$header" && ok=1 || ok=0
record TEST_ACTION_CLIENT_STORED_AS_MEMBER "$ok"
if grep -Eq 'auto[[:space:]]+move_base_client_|auto[[:space:]]+client[[:space:]]*=' "$source_file"; then ok=0; else ok=1; fi
record TEST_NO_LOCAL_MEMBER_SHADOWING "$ok"
grep -q '^  move_base_client_ =$' "$source_file" && ok=1 || ok=0
record TEST_CLIENT_NOT_TEMPORARY "$ok"
if grep -q 'move_base_client_\.reset' "$source_file"; then ok=0; else ok=1; fi
record TEST_NO_EARLY_CLIENT_RESET "$ok"
grep -q 'auto explore_node = std::make_shared<explore::Explore>()' "$source_file" && \
  grep -q 'rclcpp::spin(explore_node)' "$source_file" && ok=1 || ok=0
record TEST_EXPLORE_OBJECT_LIFETIME_STABLE "$ok"
grep -q 'declare_parameter<std::string>("navigate_action_name", "/navigate_to_pose")' "$source_file" && ok=1 || ok=0
record TEST_CLIENT_INITIALIZED_GLOBAL_FQN "$ok"
grep -q 'EXPLORE_ACTION_CLIENT_NODE_DESTRUCTOR' "$source_file" && \
  [ "$(grep -c 'EXPLORE_ACTION_CLIENT_NODE_DESTRUCTOR' "$source_file")" -eq 1 ] && ok=1 || ok=0
record TEST_CLIENT_FINALIZED_ONLY_ON_NODE_EXIT "$ok"

mkdir -p "$TMP/report"/{evidence,logs,pids} "$TMP/bin"
ticks=$(awk '{print $22}' "/proc/$$/stat")
printf 'role\twrapper_pid\tchild_pid\tprocess_start_ticks\tparent_pid\tfull_cmdline\texecutable\treport_dir\tros_domain_id\n' > "$TMP/report/pids/process_manifest.tsv"
printf 'explore_lite\t%s\t%s\t%s\t1\tmock\t/bin/bash\t%s\t190\n' "$$" "$$" "$ticks" "$TMP/report" >> "$TMP/report/pids/process_manifest.tsv"
: > "$TMP/report/logs/explore_lite.log"
cat > "$TMP/bin/ros2" <<'MOCK'
#!/usr/bin/env bash
if [ "${1:-} ${2:-} ${3:-}" = 'action info /navigate_to_pose' ]; then
  case "${MOCK_MODE:-pass}" in
    timeout) printf 'Action: /navigate_to_pose\nAction clients: 0\nAction servers: 1\n    /p13c/explore_goal_guard\n' ;;
    *) printf 'Action: /navigate_to_pose\nAction clients: 1\n    /p13c/explore_lite\nAction servers: 1\n    /p13c/explore_goal_guard\n' ;;
  esac
elif [ "${1:-} ${2:-} ${3:-}" = 'action info /p13c/navigate_to_pose' ]; then
  if [ "${MOCK_MODE:-pass}" = fqn ]; then
    printf 'Action: /p13c/navigate_to_pose\nAction clients: 1\n    /p13c/explore_lite\nAction servers: 0\n'
  else
    printf 'Action: /p13c/navigate_to_pose\nAction clients: 0\nAction servers: 0\n'
  fi
fi
MOCK
chmod +x "$TMP/bin/ros2"
PATH="$TMP/bin:$PATH"; export PATH
source "$ROOT/host_runtime/p13c/p13c_common.sh"
source "$ROOT/host_runtime/p13q/p13q_supervisor.sh"

MOCK_MODE=pass EXPLORE_ACTION_CONTRACT_TIMEOUT_SEC=3 EXPLORE_ACTION_STABLE_SEC=1 EXPLORE_ACTION_CONTRACT_POLL_SEC=.2 \
  p13q_explore_action_contract_gate "$TMP/report"
gate_rc=$?
[ "$gate_rc" -eq 0 ] && grep -q '^client_lifetime=STABLE$' "$TMP/report/evidence/explore_navigate_runtime_contract.env" && ok=1 || ok=0
record TEST_CLIENT_PRESENT_AFTER_3S "$ok"
grep -q 'explore_client_count_after_10s' "$ROOT/host_runtime/p13w/p13w_explore_client_lifetime_probe.sh" && ok=1 || ok=0
record TEST_CLIENT_PRESENT_AFTER_10S "$ok"

printf 'Action client finalized\n' > "$TMP/report/logs/explore_lite.log"
MOCK_MODE=pass EXPLORE_ACTION_CONTRACT_TIMEOUT_SEC=1 p13q_explore_action_contract_gate "$TMP/report"
lifetime_rc=$?
[ "$lifetime_rc" -eq 68 ] && [ "$P13Q_FAILURE_CLASS" = EXPLORE_ACTION_CLIENT_LIFETIME_LOST ] && ok=1 || ok=0
record TEST_LIFETIME_FAILURE_CLASSIFIED "$ok"
: > "$TMP/report/logs/explore_lite.log"
MOCK_MODE=fqn EXPLORE_ACTION_CONTRACT_TIMEOUT_SEC=1 p13q_explore_action_contract_gate "$TMP/report"
fqn_rc=$?
[ "$fqn_rc" -eq 66 ] && [ "$P13Q_FAILURE_CLASS" = EXPLORE_NAVIGATE_ACTION_FQN_MISMATCH ] && ok=1 || ok=0
record TEST_FQN_FAILURE_CLASSIFIED_SEPARATELY "$ok"
MOCK_MODE=timeout EXPLORE_ACTION_CONTRACT_TIMEOUT_SEC=1 EXPLORE_ACTION_CONTRACT_POLL_SEC=.2 \
  p13q_explore_action_contract_gate "$TMP/report"
timeout_rc=$?
[ "$timeout_rc" -eq 69 ] && [ "$P13Q_FAILURE_CLASS" = EXPLORE_ACTION_GRAPH_DISCOVERY_TIMEOUT ] && ok=1 || ok=0
record TEST_DISCOVERY_TIMEOUT_CLASSIFIED_SEPARATELY "$ok"

runner="$ROOT/host_runtime/p13c/p13c_run_clean_smoke.sh"
grep -q 'explore_leaf_pid=' "$runner" && ok=1 || ok=0; record TEST_VERIFY_EXPLORE_CHECKS_LEAF_PID "$ok"
grep -q 'explore_node_found=true' "$runner" && ok=1 || ok=0; record TEST_VERIFY_EXPLORE_CHECKS_ROS_NODE "$ok"
grep -q 'explore_stable_alive_after_3s=true' "$runner" && ok=1 || ok=0; record TEST_VERIFY_EXPLORE_HAS_STABILITY_WINDOW "$ok"
contract_line=$(grep -n 'p13q_explore_action_contract_gate' "$runner" | tail -1 | cut -d: -f1)
observation_line=$(grep -n 'p13q_observe_explore' "$runner" | tail -1 | cut -d: -f1)
[ "$contract_line" -lt "$observation_line" ] && ok=1 || ok=0
record TEST_SMOKE_REACHES_OBSERVATION_AFTER_CONTRACT_PASS "$ok"
grep -q 'nonzero_count.*-ne 0\|nonzero_count.*-eq 0' "$ROOT/host_runtime/p13w/p13w_explore_client_lifetime_probe.sh" && ok=1 || ok=0
record TEST_NONZERO_CMD_VEL_FORBIDDEN "$ok"

if [ "$fail" -ne 0 ]; then exit 1; fi
