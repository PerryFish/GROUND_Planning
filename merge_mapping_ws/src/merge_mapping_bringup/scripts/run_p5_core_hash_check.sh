#!/usr/bin/env bash
set -euo pipefail
ROOT="/home/nuaa/ZHY/Ground_Explore_v4_merge_Mapping"
LOG_DIR="${ROOT}/merge_mapping_analysis/p5_real_runtime/logs"
mkdir -p "${LOG_DIR}"
MODE="${1:-after}"
OUT="${LOG_DIR}/core_hash_${MODE}.txt"
CORE_FILES=(
"Ground_Explore_v4_merge_prepare/ros2_ws/src/m-explore-ros2/explore/src/explore.cpp"
"Ground_Explore_v4_merge_prepare/ros2_ws/src/m-explore-ros2/explore/src/frontier_search.cpp"
"Ground_Explore_v4_merge_prepare/ros2_ws/src/m-explore-ros2/explore/src/costmap_client.cpp"
"_analysis/localization_mapping_extract/GNSS_ROS2/src/slam/src/LIVMapper.cpp"
"_analysis/localization_mapping_extract/GNSS_ROS2/src/slam/src/ESDFMapPublisher.cpp"
)
cd "${ROOT}"
: > "${OUT}"
for f in "${CORE_FILES[@]}"; do
  if [ -f "${f}" ]; then
    sha256sum "${f}" >> "${OUT}"
  else
    echo "NOT_FOUND  ${f}" >> "${OUT}"
  fi
done
if [ -f "${LOG_DIR}/core_hash_before.txt" ] && [ -f "${LOG_DIR}/core_hash_after.txt" ]; then
  diff -u "${LOG_DIR}/core_hash_before.txt" "${LOG_DIR}/core_hash_after.txt" > "${LOG_DIR}/core_hash_diff.txt" || true
  if [ -s "${LOG_DIR}/core_hash_diff.txt" ]; then
    echo "core_algorithm_hash_check=FAIL" > "${LOG_DIR}/p5_core_hash_status.env"
  else
    echo "core_algorithm_hash_check=PASS" > "${LOG_DIR}/p5_core_hash_status.env"
  fi
fi
cat "${OUT}"

