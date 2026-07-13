#!/usr/bin/env bash
set -uo pipefail

ROOT=${ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)}
PM="$ROOT/host_runtime/p13c/p13c_process_manager.sh"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/p13s-planner-cleanup.XXXXXX")
trap 'rm -rf "$TMP"' EXIT
HEADER=$'role\twrapper_pid\tchild_pid\tprocess_start_ticks\tparent_pid\tfull_cmdline\texecutable\treport_dir\tros_domain_id'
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

new_report() {
  local report=$1
  mkdir -p "$report"/{config,evidence,logs,pids}
  printf '%s\n' "$HEADER" > "$report/pids/process_manifest.tsv"
  printf 'expected_natural_exit_count=0\nunexpected_early_exit_count=0\n' > "$report/evidence/runtime_process_metrics.env"
  : > "$report/config/mock.yaml"
}

mkdir -p "$TMP/bin"
cat > "$TMP/bin/ros2" <<'MOCK'
#!/usr/bin/env bash
if [ "${1:-} ${2:-}" = "lifecycle set" ]; then exit 0; fi
if [ "${1:-} ${2:-}" = "node list" ]; then exit 0; fi
exit 0
MOCK
chmod +x "$TMP/bin/ros2"
PATH="$TMP/bin:$PATH"
export PATH

cat > "$TMP/stuck.py" <<'PY'
#!/usr/bin/env python3
import argparse
import signal
import time

parser = argparse.ArgumentParser()
parser.add_argument("--params-file")
parser.add_argument("--mode", choices=("term", "kill"), required=True)
args = parser.parse_args()
signal.signal(signal.SIGINT, signal.SIG_IGN)
if args.mode == "term":
    signal.signal(signal.SIGTERM, lambda _signal, _frame: raise_exit())
else:
    signal.signal(signal.SIGTERM, signal.SIG_IGN)


def spin():
    while True:
        time.sleep(0.1)


def raise_exit():
    raise SystemExit(0)


spin()
PY
chmod +x "$TMP/stuck.py"
cat > "$TMP/launcher.sh" <<'SH'
#!/usr/bin/env bash
python3 "$@"
SH
chmod +x "$TMP/launcher.sh"

term_report="$TMP/term"
new_report "$term_report"
ROS_DOMAIN_ID=190 "$PM" start planner_server "$term_report" "$TMP/launcher.sh" "$TMP/stuck.py" \
  --params-file "$term_report/config/mock.yaml" --mode term >/dev/null
P13C_SIGINT_WAIT_SEC=0.4 P13C_SIGTERM_WAIT_SEC=1 P13C_SIGKILL_WAIT_SEC=1 \
  P13C_SKIP_ROS_SOURCE=1 ROS_DOMAIN_ID=190 "$PM" stop "$term_report" > "$TMP/term.out" 2>&1
term_rc=$?
term_metrics="$term_report/evidence/process_stop_metrics.env"
grep -q '^planner_sigterm_required=1$' "$term_metrics" && [ "$term_rc" -eq 0 ] && ok=1 || ok=0
record TEST_STUCK_PLANNER_ESCALATES_TO_TERM "$ok" "rc=$term_rc"

kill_report="$TMP/kill"
new_report "$kill_report"
ROS_DOMAIN_ID=190 "$PM" start planner_server "$kill_report" "$TMP/launcher.sh" "$TMP/stuck.py" \
  --params-file "$kill_report/config/mock.yaml" --mode kill >/dev/null
P13C_SIGINT_WAIT_SEC=0.4 P13C_SIGTERM_WAIT_SEC=0.4 P13C_SIGKILL_WAIT_SEC=1 \
  P13C_SKIP_ROS_SOURCE=1 ROS_DOMAIN_ID=190 "$PM" stop "$kill_report" > "$TMP/kill.out" 2>&1
kill_rc=$?
kill_metrics="$kill_report/evidence/process_stop_metrics.env"
grep -q '^planner_sigkill_required=1$' "$kill_metrics" && \
  grep -q '^planner_shutdown_result=CLEAN_FORCED_SIGKILL_GRAPH_CONVERGED$' "$kill_metrics" && \
  [ "$kill_rc" -eq 70 ] && ok=1 || ok=0
record TEST_STUCK_PLANNER_ESCALATES_TO_KILL "$ok" "rc=$kill_rc"

grep -q 'signal=INT.*depth=0' "$TMP/kill.out" && \
  awk '/signal=INT/ {sub(/.*depth=/, "", $0); print $1}' "$TMP/kill.out" | \
    awk 'NR>1 && $1 < previous {exit 1} {previous=$1} END {exit 0}' && ok=1 || ok=0
record TEST_LEAF_TO_ROOT_STOP_ORDER "$ok"

remaining=0
while IFS=$'\x1f' read -r _ pid _; do
  if kill -0 "$pid" 2>/dev/null; then
    state=$(awk '{print $3}' "/proc/$pid/stat" 2>/dev/null)
    [ "$state" = Z ] || remaining=$((remaining + 1))
  fi
done < "$kill_report/pids/planner_server_owned_chain.usv"
[ "$remaining" -eq 0 ] && ok=1 || ok=0
record TEST_PLANNER_WRAPPER_CHAIN_REMOVED "$ok" "remaining=$remaining"

grep -q '^remaining_planner_ros_node_count=0$' "$kill_report/evidence/planner_graph_cleanup.env" && ok=1 || ok=0
record TEST_PLANNER_ROS_NODES_REMOVED "$ok"

identity_report="$TMP/identity"
new_report "$identity_report"
ROS_DOMAIN_ID=190 "$PM" start identity_role "$identity_report" sleep 30 >/dev/null
awk -F $'\x1f' -v OFS=$'\x1f' 'NR==1 {$5=999999} {print}' \
  "$identity_report/pids/identity_role_owned_chain.usv" > "$identity_report/pids/identity_role_owned_chain.usv.tmp"
mv "$identity_report/pids/identity_role_owned_chain.usv.tmp" "$identity_report/pids/identity_role_owned_chain.usv"
P13C_SIGINT_WAIT_SEC=0.2 ROS_DOMAIN_ID=190 "$PM" stop "$identity_report" > "$TMP/identity.out" 2>&1
identity_rc=$?
identity_pid=$(awk -F '\t' '$1=="identity_role" {print ($3 ? $3 : $2)}' "$identity_report/pids/process_manifest.tsv")
if [ "$identity_rc" -eq 71 ] && kill -0 "$identity_pid" 2>/dev/null && \
   grep -q '^IDENTITY_REVALIDATION_FAILED' "$TMP/identity.out"; then ok=1; else ok=0; fi
record TEST_PID_REVALIDATED_BEFORE_KILL "$ok" "rc=$identity_rc"
kill -KILL "$identity_pid" 2>/dev/null || true

if grep -Eq 'pkill|killall' "$PM"; then ok=0; else ok=1; fi
record TEST_NO_GLOBAL_NAME_BASED_KILL "$ok"

chain_lines=$(awk 'END {print NR}' "$kill_report/pids/planner_server_owned_chain.usv")
[ "$chain_lines" -ge 3 ] && ok=1 || ok=0
record TEST_THREE_LEVEL_PLANNER_CHAIN_CAPTURED "$ok" "chain_lines=$chain_lines"

source "$ROOT/host_runtime/p13c/p13c_common.sh"
precheck_report="$TMP/precheck"
mkdir -p "$TMP/proc/123"
ln -s /opt/ros/humble/lib/nav2_planner/planner_server "$TMP/proc/123/exe"
printf '/opt/ros/humble/lib/nav2_planner/planner_server\0' > "$TMP/proc/123/cmdline"
P13C_PROC_ROOT="$TMP/proc" p13c_stale_planner_precheck "$precheck_report" > "$TMP/precheck.out" 2>&1
precheck_rc=$?
[ "$precheck_rc" -eq 73 ] && grep -q '^remaining_planner_process_count=1$' \
  "$precheck_report/evidence/stale_planner_precheck.env" && ok=1 || ok=0
record TEST_STALE_PLANNER_PRECHECK_REJECTS "$ok" "rc=$precheck_rc"

if [ "$fail_count" -ne 0 ]; then exit 1; fi
