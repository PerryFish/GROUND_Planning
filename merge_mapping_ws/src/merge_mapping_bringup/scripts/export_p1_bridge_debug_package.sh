#!/usr/bin/env bash
set -euo pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4_merge_Mapping"
LOG_DIR="${ROOT}/merge_mapping_analysis/p1_bridge/logs"
mkdir -p "${LOG_DIR}"

cd "${ROOT}"
tar --exclude='merge_mapping_ws/build' \
    --exclude='merge_mapping_ws/install' \
    --exclude='merge_mapping_ws/log' \
    --exclude='Localization_and_Mapping/GNSS_ROS2.7z' \
    --exclude='_analysis/localization_mapping_extract/GNSS_ROS2/build' \
    --exclude='_analysis/localization_mapping_extract/GNSS_ROS2/install' \
    --exclude='_analysis/localization_mapping_extract/GNSS_ROS2/log' \
    -czf p1_ground_mapping_bridge_latest.tar.gz \
    merge_mapping_ws merge_mapping_analysis/p1_bridge

ls -lh p1_ground_mapping_bridge_latest.tar.gz | tee "${LOG_DIR}/export_p1_bridge_debug_package.log"
