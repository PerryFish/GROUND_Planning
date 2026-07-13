#!/usr/bin/env bash
set -euo pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4_merge_Mapping"
WS="${ROOT}/merge_mapping_ws"
LOG_DIR="${ROOT}/merge_mapping_analysis/p1_bridge/logs"
mkdir -p "${LOG_DIR}"

{
  echo "P1 build started: $(date -Is)"
  cd "${WS}"
  colcon build --symlink-install
  echo "P1 build completed: $(date -Is)"
} 2>&1 | tee "${LOG_DIR}/run_p1_build.log"
