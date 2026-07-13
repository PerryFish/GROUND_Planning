#!/usr/bin/env bash
set -uo pipefail

ROOT=${ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)}
TMP=$(mktemp -d "${TMPDIR:-/tmp}/p13q-supervisor-test.XXXXXX")
trap 'rm -rf "$TMP"' EXIT
# shellcheck disable=SC1091
source "$ROOT/host_runtime/p13c/p13c_common.sh"
# shellcheck disable=SC1091
source "$ROOT/host_runtime/p13c/p13c_runtime_gate.sh"
# shellcheck disable=SC1091
source "$ROOT/host_runtime/p13q/p13q_supervisor.sh"

fail_count=0
record() {
  local name=$1 ok=$2 detail=${3:-}
  if [ "$ok" = 1 ]; then printf '%s=PASS\n' "$name"; else
    printf '%s=FAIL detail=%s\n' "$name" "$detail"
    fail_count=$((fail_count + 1))
  fi
}

mkdir -p "$TMP/report"/{evidence,logs,pids}
printf 'role\twrapper_pid\tchild_pid\tprocess_start_ticks\tparent_pid\tfull_cmdline\texecutable\treport_dir\tros_domain_id\n' > "$TMP/report/pids/process_manifest.tsv"

p13q_role_state() {
  case "$1:$2" in
    *:bag_play) printf '%s\n' "${MOCK_BAG_STATE:-ALIVE}" ;;
    *) printf 'ALIVE\n' ;;
  esac
}
p13q_update_current_stage() { printf 'current_stage=%s\n' "$2" > "$1/evidence/current_stage.env"; }

metrics="$TMP/report/evidence/p13q_runtime_metrics.env"
cat > "$metrics" <<'EOF'
clock_latest=10.000000000
clock_stall_wall_sec=0
cloud_registered_message_count=1
ground_odom_message_count=1
map_message_count=1
tf_message_count=1
frontier_message_count=0
raw_goal_message_count=0
forwarded_goal_message_count=0
planner_path_message_count=0
EOF

start=$(date +%s)
EXPLORE_OBSERVATION_SEC=2 EXPLORE_HEARTBEAT_SEC=1 CLOCK_STALL_WALL_TIMEOUT_SEC=99 \
  p13q_observe_explore "$TMP/report" > "$TMP/observation.out" 2>&1
observation_rc=$?
elapsed=$(($(date +%s) - start))
[ "$observation_rc" -eq 67 ] && [ "$elapsed" -ge 2 ] && [ "$elapsed" -le 4 ] && ok=1 || ok=0
record TEST_OBSERVATION_USES_WALLCLOCK "$ok" "rc=$observation_rc elapsed=$elapsed"
record TEST_ROS_CLOCK_FREEZE_DOES_NOT_FREEZE_TIMEOUT "$ok"
heartbeat_count=$(grep -c EXPLORE_HEARTBEAT "$TMP/observation.out" || true)
[ "$heartbeat_count" -ge 2 ] && ok=1 || ok=0
record TEST_HEARTBEAT_EVERY_FIVE_WALL_SECONDS "$ok" "test_interval=1 heartbeat_count=$heartbeat_count"
[ "$observation_rc" -ne 0 ] && ok=1 || ok=0
record TEST_OBSERVATION_TIMEOUT_RETURNS_NONZERO "$ok"

sed -i 's/raw_goal_message_count=0/raw_goal_message_count=1/; s/forwarded_goal_message_count=0/forwarded_goal_message_count=1/; s/planner_path_message_count=0/planner_path_message_count=1/' "$metrics"
EXPLORE_OBSERVATION_SEC=10 EXPLORE_HEARTBEAT_SEC=1 p13q_observe_explore "$TMP/report" > "$TMP/pass.out" 2>&1
pass_rc=$?
[ "$pass_rc" -eq 0 ] && [ "$P13Q_OBSERVATION_RESULT" = PASS_EARLY ] && ok=1 || ok=0
record TEST_PASS_CAN_EXIT_OBSERVATION_EARLY "$ok" "rc=$pass_rc"

sed -i 's/raw_goal_message_count=1/raw_goal_message_count=0/; s/forwarded_goal_message_count=1/forwarded_goal_message_count=0/; s/planner_path_message_count=1/planner_path_message_count=0/' "$metrics"
MOCK_BAG_STATE=COMPLETED
EXPLORE_OBSERVATION_SEC=10 EXPLORE_HEARTBEAT_SEC=1 p13q_observe_explore "$TMP/report" > "$TMP/bag.out" 2>&1
bag_rc=$?
[ "$bag_rc" -eq 64 ] && [ "$P13Q_FAILURE_CLASS" = BAG_PLAYBACK_COMPLETED_BEFORE_SMOKE_PASS ] && ok=1 || ok=0
record TEST_BAG_NATURAL_EXIT_DETECTED "$ok" "rc=$bag_rc"
record TEST_BAG_END_BEFORE_PASS_STOPS_RUN "$ok"

MOCK_BAG_STATE=ALIVE
sed -i 's/clock_stall_wall_sec=0/clock_stall_wall_sec=20/' "$metrics"
EXPLORE_OBSERVATION_SEC=10 CLOCK_STALL_WALL_TIMEOUT_SEC=10 p13q_observe_explore "$TMP/report" > "$TMP/clock.out" 2>&1
clock_rc=$?
[ "$clock_rc" -eq 65 ] && [ "$P13Q_FAILURE_CLASS" = CLOCK_STALLED_WHILE_BAG_PROCESS_ALIVE ] && ok=1 || ok=0
record TEST_CLOCK_STALL_CLASSIFIED "$ok" "rc=$clock_rc"

mkdir -p "$TMP/bin"
cat > "$TMP/bin/ros2" <<'MOCK'
#!/usr/bin/env bash
if [ "${MOCK_ROS2_SLEEP:-0}" = 1 ]; then sleep 10; fi
if [ "${1:-} ${2:-} ${3:-}" = "action info /navigate_to_pose" ]; then
  printf 'Action: /navigate_to_pose\nAction clients: 1\n    /p13c/explore_lite\nAction servers: 1\n    /p13c/explore_goal_guard\n'
elif [ "${1:-} ${2:-} ${3:-}" = "action info /p13c/navigate_to_pose" ]; then
  if [ "${MOCK_ACTION_MISMATCH:-0}" = 1 ]; then
    printf 'Action: /p13c/navigate_to_pose\nAction clients: 1\n    /p13c/explore_lite\nAction servers: 0\n'
  else
    printf 'Action: /p13c/navigate_to_pose\nAction clients: 0\nAction servers: 0\n'
  fi
else
  printf '/mock\n'
fi
MOCK
chmod +x "$TMP/bin/ros2"
PATH="$TMP/bin:$PATH"; export PATH
MOCK_ACTION_MISMATCH=1; export MOCK_ACTION_MISMATCH
p13q_explore_action_contract_gate "$TMP/report"; mismatch_rc=$?
[ "$mismatch_rc" -eq 66 ] && [ "$P13Q_FAILURE_CLASS" = EXPLORE_NAVIGATE_ACTION_FQN_MISMATCH ] && ok=1 || ok=0
record TEST_EXPLORE_ACTION_MISMATCH_FAILS_FAST "$ok" "rc=$mismatch_rc"
MOCK_ACTION_MISMATCH=0; export MOCK_ACTION_MISMATCH
p13q_explore_action_contract_gate "$TMP/report"; match_rc=$?
[ "$match_rc" -eq 0 ] && ok=1 || ok=0
record TEST_EXPLORE_ACTION_MATCH_CONTINUES "$ok" "rc=$match_rc"

grep -Fq 'declare_parameter<std::string>("navigate_action_name", "/navigate_to_pose")' \
  "$ROOT/p10_explore_ws/src/m-explore-ros2/explore/src/explore.cpp" && \
  grep -Fq 'navigate_action_name:="$P13C_NAVIGATE_ACTION"' "$ROOT/host_runtime/p13c/p13c_run_clean_smoke.sh" && \
  strings "$ROOT/p10_explore_ws/install/explore_lite/lib/explore_lite/explore" | grep -F navigate_action_name >/dev/null && ok=1 || ok=0
record TEST_EXPLORE_NAVIGATE_PARAMETER_PRESENT "$ok"
grep -Fq 'wait_for_action_server(std::chrono::seconds(10))' \
  "$ROOT/p10_explore_ws/src/m-explore-ros2/explore/src/explore.cpp" && ok=1 || ok=0
record TEST_EXPLORE_ACTION_WAIT_BOUNDED "$ok"

MOCK_ROS2_SLEEP=1; export MOCK_ROS2_SLEEP
P13C_DIAGNOSTIC_COMMAND_TIMEOUT_SEC=0.2 p13c_capture_command_evidence "$TMP/report/evidence/blocking_command.txt" ros2 node list
grep -q '^command_result=COMMAND_TIMEOUT$' "$TMP/report/evidence/blocking_command.txt" && ok=1 || ok=0
record TEST_BLOCKING_ROS2_COMMAND_TIMES_OUT "$ok"
unset MOCK_ROS2_SLEEP

cat > "$TMP/main.py" <<'EOF'
#!/usr/bin/env python3
import signal
import sys
import time
signal.signal(signal.SIGINT, lambda _signum, _frame: sys.exit(130))
while True:
    time.sleep(0.1)
EOF
chmod +x "$TMP/main.py"
"$TMP/main.py" & watched_pid=$!
mkdir -p "$TMP/watchdog/evidence"
printf 'current_stage=TEST\n' > "$TMP/watchdog/evidence/current_stage.env"
PATH=/usr/bin:/bin "$ROOT/host_runtime/p13q/p13q_wallclock_watchdog.sh" --main-pid "$watched_pid" --timeout-sec 1 \
  --report-dir "$TMP/watchdog" --stage-file "$TMP/watchdog/evidence/current_stage.env" --start-epoch "$(( $(date +%s) - 5 ))" \
  > "$TMP/watchdog.out" 2>&1 & watchdog_pid=$!
for _ in $(seq 1 30); do kill -0 "$watched_pid" 2>/dev/null || break; sleep 0.2; done
if kill -0 "$watched_pid" 2>/dev/null; then kill -TERM "$watched_pid"; fi
wait "$watched_pid" 2>/dev/null; watched_rc=$?
wait "$watchdog_pid" 2>/dev/null || true
[ "$watched_rc" -eq 130 ] && test -s "$TMP/watchdog/evidence/watchdog_timeout.env" && ok=1 || ok=0
record TEST_TOTAL_SMOKE_TIMEOUT "$ok" "main_rc=$watched_rc"

grep -Fq 'FAILURE_CLASS=USER_INTERRUPTED' "$ROOT/host_runtime/p13c/p13c_run_clean_smoke.sh" && \
  grep -Fq 'p13c_signal_handler INT 130' "$ROOT/host_runtime/p13c/p13c_run_clean_smoke.sh" && ok=1 || ok=0
record TEST_USER_INTERRUPT_RETURNS_130 "$ok"
if grep -qE '\|[[:space:]]*tee' "$ROOT/host_runtime/p13c/p13c_process_manager.sh"; then ok=0; else ok=1; fi
record TEST_CLEANUP_PIPE_SIGPIPE_NOT_141 "$ok"

empty="$TMP/empty"; mkdir -p "$empty"/{logs,evidence,pids}
printf 'role\twrapper_pid\tchild_pid\tprocess_start_ticks\tparent_pid\tfull_cmdline\texecutable\treport_dir\tros_domain_id\n' > "$empty/pids/process_manifest.tsv"
timeout 2s "$ROOT/host_runtime/p13c/p13c_process_manager.sh" stop "$empty" > "$TMP/cleanup.out" 2>&1; cleanup_rc=$?
[ "$cleanup_rc" -eq 0 ] && ok=1 || ok=0
record TEST_CLEANUP_FINISHES_WITHIN_TIMEOUT "$ok" "rc=$cleanup_rc"

( source "$ROOT/host_runtime/p13q/p13q_supervisor.sh"
  mkdir -p "$TMP/stage"/{evidence,pids}
  printf 'role\twrapper_pid\tchild_pid\tprocess_start_ticks\tparent_pid\tfull_cmdline\texecutable\treport_dir\tros_domain_id\n' > "$TMP/stage/pids/process_manifest.tsv"
  p13q_update_current_stage "$TMP/stage" TEST_STAGE 999
  grep -q '^current_stage=TEST_STAGE$' "$TMP/stage/evidence/current_stage.env" && grep -q '^main_pid=999$' "$TMP/stage/evidence/current_stage.env"
); stage_rc=$?
[ "$stage_rc" -eq 0 ] && ok=1 || ok=0
record TEST_CURRENT_STAGE_FILE_UPDATED "$ok"

if [ "$fail_count" -ne 0 ]; then exit 1; fi
