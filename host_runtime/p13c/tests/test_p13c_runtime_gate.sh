#!/usr/bin/env bash
set -uo pipefail

ROOT=${ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)}
TMP=$(mktemp -d "${TMPDIR:-/tmp}/p13c-runtime-gate-test.XXXXXX")
trap 'rm -rf "$TMP"' EXIT
# shellcheck disable=SC1091
source "$ROOT/host_runtime/p13c/p13c_runtime_gate.sh"
PM="$ROOT/host_runtime/p13c/p13c_process_manager.sh"
HEADER=$'role\twrapper_pid\tchild_pid\tprocess_start_ticks\tparent_pid\tfull_cmdline\texecutable\treport_dir\tros_domain_id'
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

new_report() {
  local path=$1
  mkdir -p "$path"/{logs,evidence,pids}
  printf '%s\n' "$HEADER" > "$path/pids/process_manifest.tsv"
  printf 'expected_natural_exit_count=0\nunexpected_early_exit_count=0\n' > "$path/evidence/runtime_process_metrics.env"
  p13c_stage_timeline_init "$path"
}

alive_report="$TMP/alive"
new_report "$alive_report"
ROS_DOMAIN_ID=190 "$PM" start alive_role "$alive_report" sleep 30 >/dev/null
CURRENT_STAGE=VERIFY_ALIVE_ROLE
if P13C_LIVENESS_WAIT_SEC=0.1 P13C_SKIP_NODE_CHECK=1 p13c_process_alive_gate "$alive_report" alive_role "" > "$TMP/alive.out" 2> "$TMP/alive.err"; then ok=1; else ok=0; fi
record TEST_PROCESS_ALIVE_GATE_PASS "$ok" "gate rc 0" "$(tr '\n' ' ' < "$TMP/alive.err")"
ROS_DOMAIN_ID=190 "$PM" stop "$alive_report" > "$TMP/alive.stop" 2>&1

dead_report="$TMP/dead"
new_report "$dead_report"
ROS_DOMAIN_ID=190 "$PM" start dead_role "$dead_report" bash -c 'sleep 0.6; echo "Traceback (most recent call last):"; echo "mock bridge failure"; exit 7' >/dev/null
CURRENT_STAGE=VERIFY_DEAD_ROLE
if P13C_LIVENESS_WAIT_SEC=1 P13C_SKIP_NODE_CHECK=1 p13c_process_alive_gate "$dead_report" dead_role "" > "$TMP/dead.out" 2> "$TMP/dead.err"; then dead_rc=0; else dead_rc=$?; fi
if [ "$dead_rc" -eq 41 ] && grep -q '^unexpected_early_exit_count=1$' "$dead_report/evidence/runtime_process_metrics.env" && grep -q '^process_exit_code=7$' "$TMP/dead.err"; then ok=1; else ok=0; fi
record TEST_PROCESS_DIED_EARLY_DETECTED "$ok" "rc=41 process_exit_code=7 unexpected_early_exit_count=1" "rc=$dead_rc $(tr '\n' ' ' < "$dead_report/evidence/runtime_process_metrics.env") $(tr '\n' ' ' < "$TMP/dead.err")"
if grep -q 'last_50_log_lines=' "$TMP/dead.err" && grep -q 'mock bridge failure' "$TMP/dead.err"; then ok=1; else ok=0; fi
record TEST_PLANAR_BRIDGE_LOG_SURFACED "$ok" "failure log printed" "$(tr '\n' ' ' < "$TMP/dead.err")"
ROS_DOMAIN_ID=190 "$PM" stop "$dead_report" > "$TMP/dead.stop" 2>&1

unique_root="$TMP/unique"
first=$(p13c_allocate_report_dir "$unique_root" v6_p13c_smoke)
printf 'preserve-old-evidence\n' > "$first/marker"
second=$(p13c_allocate_report_dir "$unique_root" v6_p13c_smoke)
if [ "$first" != "$second" ] && [ -d "$first" ] && [ -d "$second" ]; then ok=1; else ok=0; fi
record TEST_UNIQUE_REPORT_DIR "$ok" "two different directories" "first=$first second=$second"
if [ "$(<"$first/marker")" = preserve-old-evidence ]; then ok=1; else ok=0; fi
record TEST_OLD_REPORT_NOT_OVERWRITTEN "$ok" preserve-old-evidence "$(<"$first/marker")"

if [ "$fail_count" -ne 0 ]; then
  exit 1
fi
