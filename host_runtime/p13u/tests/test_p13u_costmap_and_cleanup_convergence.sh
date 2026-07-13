#!/usr/bin/env bash
set -uo pipefail

ROOT=${ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)}
PM="$ROOT/host_runtime/p13c/p13c_process_manager.sh"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/p13u-tests.XXXXXX")
trap 'rm -rf "$TMP"' EXIT
HEADER=$'role\twrapper_pid\tchild_pid\tprocess_start_ticks\tparent_pid\tfull_cmdline\texecutable\treport_dir\tros_domain_id'
fail=0
record() { if [ "$2" = 1 ]; then printf '%s=PASS\n' "$1"; else printf '%s=FAIL detail=%s\n' "$1" "${3:-}"; fail=$((fail+1)); fi; }

mkdir -p "$TMP/bin"
cat > "$TMP/bin/ros2" <<'MOCK'
#!/usr/bin/env bash
if [ "${1:-} ${2:-}" = "lifecycle set" ]; then exit 0; fi
if [ "${1:-} ${2:-}" = "node list" ]; then
  count=0; [ -f "$MOCK_GRAPH_COUNT" ] && count=$(<"$MOCK_GRAPH_COUNT")
  count=$((count+1)); printf '%s\n' "$count" > "$MOCK_GRAPH_COUNT"
  if [ "${MOCK_GRAPH_MODE:-delayed}" = ghost ] || [ "$count" -le 2 ]; then
    printf '/p13c/planner_server\n/p13c/global_costmap/global_costmap\n'
  fi
  exit 0
fi
exit 0
MOCK
chmod +x "$TMP/bin/ros2"
PATH="$TMP/bin:$PATH"; export PATH

cat > "$TMP/stuck.py" <<'PY'
import signal, time
signal.signal(signal.SIGINT, signal.SIG_IGN)
signal.signal(signal.SIGTERM, signal.SIG_IGN)
while True: time.sleep(0.1)
PY

new_report() {
  mkdir -p "$1"/{config,evidence,logs,pids}
  printf '%s\n' "$HEADER" > "$1/pids/process_manifest.tsv"
  printf 'expected_natural_exit_count=0\nunexpected_early_exit_count=0\n' > "$1/evidence/runtime_process_metrics.env"
  : > "$1/config/mock.yaml"
}

delayed="$TMP/delayed"; new_report "$delayed"
MOCK_GRAPH_COUNT="$TMP/delayed.count"; export MOCK_GRAPH_COUNT
ROS_DOMAIN_ID=190 "$PM" start planner_server "$delayed" python3 "$TMP/stuck.py" --params-file "$delayed/config/mock.yaml" >/dev/null
P13C_SKIP_ROS_SOURCE=1 P13C_SIGINT_WAIT_SEC=.2 P13C_SIGTERM_WAIT_SEC=.2 P13C_SIGKILL_WAIT_SEC=.5 \
  PLANNER_GRAPH_CONVERGENCE_TIMEOUT_SEC=3 PLANNER_GRAPH_POLL_INTERVAL_SEC=.1 \
  ROS_DOMAIN_ID=190 "$PM" stop "$delayed" > "$TMP/delayed.out" 2>&1
delayed_rc=$?
grep -q '^planner_shutdown_result=CLEAN_FORCED_SIGKILL_GRAPH_CONVERGED$' "$delayed/evidence/process_stop_metrics.env" && \
  [ "$delayed_rc" -eq 70 ] && ok=1 || ok=0
record TEST_PROCESS_ZERO_GRAPH_DELAYED_THEN_ZERO "$ok" "rc=$delayed_rc"
grep -q 'ROS2CLI_DISABLE_DAEMON=1 ros2 node list' "$PM" && ok=1 || ok=0
record TEST_GRAPH_QUERY_USES_NO_DAEMON "$ok"
[ "$delayed_rc" -eq 70 ] && ok=1 || ok=0
record TEST_FORCED_KILL_GRAPH_CONVERGED_RETURNS_70 "$ok"

ghost="$TMP/ghost"; new_report "$ghost"
MOCK_GRAPH_COUNT="$TMP/ghost.count"; MOCK_GRAPH_MODE=ghost; export MOCK_GRAPH_COUNT MOCK_GRAPH_MODE
ROS_DOMAIN_ID=190 "$PM" start planner_server "$ghost" python3 "$TMP/stuck.py" --params-file "$ghost/config/mock.yaml" >/dev/null
P13C_SKIP_ROS_SOURCE=1 P13C_SIGINT_WAIT_SEC=.2 P13C_SIGTERM_WAIT_SEC=.2 P13C_SIGKILL_WAIT_SEC=.5 \
  PLANNER_GRAPH_CONVERGENCE_TIMEOUT_SEC=1 PLANNER_GRAPH_POLL_INTERVAL_SEC=.1 \
  ROS_DOMAIN_ID=190 "$PM" stop "$ghost" > "$TMP/ghost.out" 2>&1
ghost_rc=$?
[ "$ghost_rc" -eq 72 ] && grep -q '^planner_shutdown_result=ROS_GRAPH_GHOST_TIMEOUT$' \
  "$ghost/evidence/process_stop_metrics.env" && ok=1 || ok=0
record TEST_GRAPH_GHOST_TIMEOUT_RETURNS_72 "$ok" "rc=$ghost_rc"
unset MOCK_GRAPH_MODE

source "$ROOT/host_runtime/p13c/p13c_common.sh"
( set -u; unset AMENT_TRACE_SETUP_FILES || true; RUNTIME_ENV="$TMP/missing-runtime.env" p13c_safe_source_ros_environment "$ROOT" )
source_rc=$?
[ "$source_rc" -eq 0 ] && ok=1 || ok=0
record TEST_ROS_SOURCE_WITH_NOUNSET_SAFE "$ok"
( set -u; RUNTIME_ENV="$TMP/missing-runtime.env" p13c_safe_source_ros_environment "$ROOT"; case $- in *u*) exit 0;; *) exit 1;; esac )
nounset_rc=$?
[ "$nounset_rc" -eq 0 ] && ok=1 || ok=0
record TEST_NOUNSET_STATE_RESTORED "$ok"

config="$ROOT/host_runtime/p13u/config/p13u_nav2_params.yaml"
python3 - "$config" <<'PY'
import sys, yaml
d=yaml.safe_load(open(sys.argv[1]))
c=d['/p13c/global_costmap/global_costmap']['ros__parameters']
assert c['static_layer']['map_topic']=='/map'
assert c['static_layer']['map_subscribe_transient_local'] is True
assert c['static_layer']['subscribe_to_updates'] is False
assert c['global_frame']=='map' and c['robot_base_frame']=='base_footprint'
PY
yaml_rc=$?
[ "$yaml_rc" -eq 0 ] && ok=1 || ok=0; record TEST_STATIC_LAYER_MAP_TOPIC_ABSOLUTE "$ok"
grep -q 'durability=DurabilityPolicy.TRANSIENT_LOCAL' "$ROOT/merge_mapping_ws/src/p12_canonical_map_tools/p12_canonical_map_tools/p12_ground_raytrace_projector.py" && \
  grep -q 'map_subscribe_transient_local: true' "$config" && ok=1 || ok=0
record TEST_MAP_QOS_COMPATIBLE "$ok"
grep -q 'subscribe_to_updates: false' "$config" && ! grep -Rqs 'create_publisher.*map_updates' "$ROOT/merge_mapping_ws/src/p12_canonical_map_tools" && ok=1 || ok=0
record TEST_NO_MAP_UPDATES_WITHOUT_PUBLISHER "$ok"
grep -q '^"/p13c/global_costmap/global_costmap":' "$config" && ok=1 || ok=0
record TEST_NESTED_COSTMAP_PARAMS_APPLIED "$ok"

runner="$ROOT/host_runtime/p13c/p13c_run_clean_smoke.sh"
costmap_line=$(grep -n 'CURRENT_STAGE=WAIT_GLOBAL_COSTMAP_READY' "$runner" | cut -d: -f1)
guard_line=$(grep -n 'p13c_start_event START_GUARD' "$runner" | cut -d: -f1)
explore_line=$(grep -n 'p13c_start_event START_EXPLORE' "$runner" | cut -d: -f1)
[ "$costmap_line" -lt "$guard_line" ] && ok=1 || ok=0; record TEST_COSTMAP_GATE_BEFORE_GUARD "$ok"
[ "$costmap_line" -lt "$explore_line" ] && ok=1 || ok=0; record TEST_COSTMAP_GATE_BEFORE_EXPLORE "$ok"

known="$ROOT/host_runtime/p13u/p13u_known_goal_compute.py"
grep -q 'lookup_transform("map", "base_footprint"' "$known" && grep -q 'goal.use_start = True' "$known" && ok=1 || ok=0
record TEST_KNOWN_GOAL_USES_RUNTIME_START "$ok"
grep -q 'MANUAL_COMPUTE_PROBE_NOT_COUNTED_AS_EXPLORE_SUCCESS' "$known" && ok=1 || ok=0
record TEST_KNOWN_GOAL_NOT_EXPLORE_SUCCESS "$ok"
grep -q '^functional_pass=NO$' "$delayed/evidence/process_stop_metrics.env" && ok=1 || ok=0
record TEST_FORCED_CLEANUP_NOT_FUNCTIONAL_PASS "$ok"

if [ "$fail" -ne 0 ]; then exit 1; fi
