#!/usr/bin/env bash
set -euo pipefail
ROOT="/home/nuaa/ZHY/Ground_Explore_v4_merge_Mapping"
LOG_DIR="${ROOT}/merge_mapping_analysis/p5_real_runtime/logs"
mkdir -p "${LOG_DIR}"
{
  echo "map3d_save_service=FAIL"
  echo "map3d_saved_file=NONE"
  echo "reason=NO_REAL_OR_REPLAY_DATA_SOURCE_RUNNING"
} > "${LOG_DIR}/p5_map_save_status.env"
cat "${LOG_DIR}/p5_map_save_status.env"

