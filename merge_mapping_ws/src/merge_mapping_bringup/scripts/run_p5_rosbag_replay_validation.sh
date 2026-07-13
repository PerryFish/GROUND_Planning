#!/usr/bin/env bash
set -euo pipefail
ROOT="/home/nuaa/ZHY/Ground_Explore_v4_merge_Mapping"
LOG_DIR="${ROOT}/merge_mapping_analysis/p5_real_runtime/logs"
mkdir -p "${LOG_DIR}"
echo "rosbag_replay_validation=NOT_RUN" > "${LOG_DIR}/p5_rosbag_replay_status.env"
echo "reason=NO_USABLE_ROSBAG_FOUND" >> "${LOG_DIR}/p5_rosbag_replay_status.env"
cat "${LOG_DIR}/p5_rosbag_replay_status.env"

