#!/usr/bin/env bash
set -euo pipefail
ROOT=${ROOT:-/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping}
source "$ROOT/host_runtime/p13c/p13c_env.sh"
source "$ROOT/host_runtime/p13/p13_fast_livo_runtime.env"
echo "P13C raw end-to-end uses: $FAST_LIVO_RUNTIME_COMMAND"
echo "Run full derived first; this script is prepared to launch FAST-LIVO and raw bag in the same isolated domain."
echo "Implementation intentionally deferred until PASS_DERIVED_BAG_LOCALIZATION_MAPPING_EXPLORE_PLANNING evidence exists."
