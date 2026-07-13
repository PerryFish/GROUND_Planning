#!/usr/bin/env bash
set -euo pipefail
ROOT="/home/nuaa/ZHY/Ground_Explore_v4_merge_Mapping"
LOG_DIR="${ROOT}/merge_mapping_analysis/p5_real_runtime/logs"
mkdir -p "${LOG_DIR}"
echo "fast_livo_readonly_validation=NOT_RUN" > "${LOG_DIR}/p5_fast_livo_readonly_status.env"
echo "reason=AUTO_START_NOT_SAFE_WITHOUT_SENSOR_READINESS_CONFIRMATION" >> "${LOG_DIR}/p5_fast_livo_readonly_status.env"
cat "${LOG_DIR}/p5_fast_livo_readonly_status.env"

