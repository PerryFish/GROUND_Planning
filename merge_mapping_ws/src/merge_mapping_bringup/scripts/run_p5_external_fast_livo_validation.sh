#!/usr/bin/env bash
set -euo pipefail
ROOT="/home/nuaa/ZHY/Ground_Explore_v4_merge_Mapping"
LOG_DIR="${ROOT}/merge_mapping_analysis/p5_real_runtime/logs"
mkdir -p "${LOG_DIR}"
echo "external_fast_livo_validation=NOT_RUN" > "${LOG_DIR}/p5_external_fast_livo_status.env"
echo "reason=NO_EXTERNAL_FAST_LIVO_TOPICS_WERE_PROVIDED_IN_THIS_RUN" >> "${LOG_DIR}/p5_external_fast_livo_status.env"
cat "${LOG_DIR}/p5_external_fast_livo_status.env"

