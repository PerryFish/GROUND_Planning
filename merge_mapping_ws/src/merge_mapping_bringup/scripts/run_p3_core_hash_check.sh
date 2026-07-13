#!/usr/bin/env bash
set -euo pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4_merge_Mapping"
LOG_DIR="${ROOT}/merge_mapping_analysis/p3_ground_explore_readonly/logs"
mkdir -p "${LOG_DIR}"
AFTER="${LOG_DIR}/core_hash_after.txt"
DIFF="${LOG_DIR}/core_hash_diff.txt"
STATUS="${LOG_DIR}/p3_core_hash_status.env"
CORE_FILES=(
"Ground_Explore_v4_merge_prepare/ros2_ws/src/m-explore-ros2/explore/src/explore.cpp"
"Ground_Explore_v4_merge_prepare/ros2_ws/src/m-explore-ros2/explore/src/frontier_search.cpp"
"Ground_Explore_v4_merge_prepare/ros2_ws/src/m-explore-ros2/explore/src/costmap_client.cpp"
"_analysis/localization_mapping_extract/GNSS_ROS2/src/slam/src/LIVMapper.cpp"
"_analysis/localization_mapping_extract/GNSS_ROS2/src/slam/src/ESDFMapPublisher.cpp"
)
cd "${ROOT}"
: > "${AFTER}"
for f in "${CORE_FILES[@]}"; do
  if [ -f "${f}" ]; then sha256sum "${f}" >> "${AFTER}"; else echo "NOT_FOUND  ${f}" >> "${AFTER}"; fi
done
diff -u "${LOG_DIR}/core_hash_before.txt" "${AFTER}" > "${DIFF}" || true
if [ -s "${DIFF}" ]; then result=FAIL; else result=PASS; fi
echo "core_algorithm_hash_check=${result}" > "${STATUS}"
cat "${STATUS}"
