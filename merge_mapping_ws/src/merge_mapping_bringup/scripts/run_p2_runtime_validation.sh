#!/usr/bin/env bash
set -euo pipefail

MODE="${1:-synthetic}"
ROOT="/home/nuaa/ZHY/Ground_Explore_v4_merge_Mapping"
if [ "${MODE}" = "synthetic" ]; then
  exec "${ROOT}/merge_mapping_ws/src/merge_mapping_bringup/scripts/run_p2_synthetic_validation.sh"
elif [ "${MODE}" = "bag" ]; then
  exec "${ROOT}/merge_mapping_ws/src/merge_mapping_bringup/scripts/run_p2_bag_replay_probe.sh"
elif [ "${MODE}" = "fast_livo" ]; then
  exec "${ROOT}/merge_mapping_ws/src/merge_mapping_bringup/scripts/run_p2_fast_livo_readonly_probe.sh"
else
  echo "Unsupported P2 mode: ${MODE}" >&2
  exit 2
fi
