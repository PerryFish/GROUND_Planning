#!/usr/bin/env bash
set -euo pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4_merge_Mapping"
cd "${ROOT}"
tar --exclude='merge_mapping_ws/build' \
    --exclude='merge_mapping_ws/install' \
    --exclude='merge_mapping_ws/log' \
    --exclude='Localization_and_Mapping/GNSS_ROS2.7z' \
    --exclude='_analysis/localization_mapping_extract/GNSS_ROS2/build' \
    --exclude='_analysis/localization_mapping_extract/GNSS_ROS2/install' \
    --exclude='_analysis/localization_mapping_extract/GNSS_ROS2/log' \
    --exclude='merge_mapping_runtime/maps/*.pcd' \
    -czf p2_fast_livo_adapter_runtime_latest.tar.gz \
    merge_mapping_ws merge_mapping_analysis/p2_runtime merge_mapping_runtime/maps
ls -lh p2_fast_livo_adapter_runtime_latest.tar.gz
