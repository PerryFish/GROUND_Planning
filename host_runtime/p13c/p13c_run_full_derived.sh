#!/usr/bin/env bash
set -euo pipefail
ROOT=${ROOT:-/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping}
# shellcheck disable=SC1091
source "$ROOT/host_runtime/p13c/p13c_runtime_gate.sh"
# shellcheck disable=SC1091
source "$ROOT/host_runtime/p13c/p13c_action_contract.sh"
p13c_validate_action_contract_values
source "$ROOT/host_runtime/p13c/p13c_env.sh"
MODE=full REPORT_ROOT=${REPORT_ROOT:-$ROOT/reports/p13c_clean_full_pipeline} REPORT_DIR=${REPORT_DIR:-} RATE=${RATE:-0.5} BAG_TIMEOUT_SEC=0 exec "$ROOT/host_runtime/p13c/p13c_run_clean_smoke.sh"
