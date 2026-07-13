#!/usr/bin/env bash
set -euo pipefail

ROOT=${ROOT:-/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping}
source_mode=
visual=1
rate=0.5
runtime_sec=300
report_root=
diagnostic=0
while [ "$#" -gt 0 ]; do
  case "$1" in
    --source) source_mode=$2; shift 2 ;;
    --visual) visual=$2; shift 2 ;;
    --rate) rate=$2; shift 2 ;;
    --runtime-sec) runtime_sec=$2; shift 2 ;;
    --report-root) report_root=$2; shift 2 ;;
    --diagnostic) diagnostic=1; shift ;;
    *) printf 'P13X_UNKNOWN_ARGUMENT=%s\n' "$1" >&2; exit 2 ;;
  esac
done
case "$source_mode" in
  derived-bag)
    export SOURCE_MODE=derived-bag VISUAL="$visual" RATE="$rate" P13I_DIAGNOSTIC="$diagnostic"
    [ -z "$report_root" ] || export REPORT_ROOT="$report_root"
    exec "$ROOT/host_runtime/p13x/p13x_run_full_derived_shadow.sh"
    ;;
  live)
    # Live mode has no bag or synthetic fallback. It must observe existing host inputs.
    "$ROOT/host_runtime/p13x/p13x_live_sensor_preflight.sh"
    export SOURCE_MODE=live VISUAL="$visual" RATE="$rate" RUNTIME_SEC="$runtime_sec" P13I_DIAGNOSTIC="$diagnostic"
    [ -z "$report_root" ] || export REPORT_ROOT="$report_root"
    exec "$ROOT/host_runtime/p13x/p13x_run_full_derived_shadow.sh"
    ;;
  *)
    printf 'P13X_SOURCE_REQUIRED expected=derived-bag_or_live\n' >&2
    exit 2
    ;;
esac
