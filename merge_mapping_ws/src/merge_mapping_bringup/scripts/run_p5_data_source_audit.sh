#!/usr/bin/env bash
set -euo pipefail
ROOT="/home/nuaa/ZHY/Ground_Explore_v4_merge_Mapping"
REPORT_DIR="${ROOT}/merge_mapping_analysis/p5_real_runtime"
LOG_DIR="${REPORT_DIR}/logs"
STATUS="${LOG_DIR}/p5_data_source_status.env"
mkdir -p "${LOG_DIR}"
cd "${ROOT}"

find "${ROOT}" -type f \( -name "metadata.yaml" -o -name "*.db3" -o -name "*.mcap" \) \
  2>/dev/null | sort > "${LOG_DIR}/rosbag_candidates.txt"

find Localization_and_Mapping _analysis Ground_Explore_v4_merge_prepare merge_mapping_ws \
  -type f \( -name "*.launch.py" -o -name "*.launch" -o -name "*.xml" -o -name "*.yaml" \) \
  2>/dev/null | sort > "${LOG_DIR}/fast_livo_launch_and_config_candidates.txt"

find _analysis/localization_mapping_extract/GNSS_ROS2 Localization_and_Mapping \
  -type f \( -name "package.xml" -o -name "CMakeLists.txt" -o -name "*.cpp" -o -name "*.hpp" -o -name "*.py" \) \
  2>/dev/null | sort > "${LOG_DIR}/fast_livo_source_inventory.txt"

: > "${LOG_DIR}/rosbag_info_all.txt"
usable_rosbag_found=NO
selected_rosbag=NONE
if [ -s "${LOG_DIR}/rosbag_candidates.txt" ]; then
  while read -r candidate; do
    [ -n "${candidate}" ] || continue
    if [ "$(basename "${candidate}")" = "metadata.yaml" ]; then
      bag_dir="$(dirname "${candidate}")"
    else
      bag_dir="$(dirname "${candidate}")"
    fi
    {
      echo "===== ros2 bag info ${bag_dir} ====="
      timeout 15s ros2 bag info "${bag_dir}" || true
    } >> "${LOG_DIR}/rosbag_info_all.txt" 2>&1
  done < "${LOG_DIR}/rosbag_candidates.txt"
  if grep -q "/cloud_registered" "${LOG_DIR}/rosbag_info_all.txt" && grep -q "/aft_mapped_to_init" "${LOG_DIR}/rosbag_info_all.txt"; then
    usable_rosbag_found=YES
    selected_rosbag="$(grep -m1 '===== ros2 bag info ' "${LOG_DIR}/rosbag_info_all.txt" | sed 's/^===== ros2 bag info //; s/ =====$//')"
  fi
fi

rosbag_available=NO
if [ -s "${LOG_DIR}/rosbag_candidates.txt" ]; then rosbag_available=YES; fi
fast_livo_launch_candidates_found=NO
if grep -Eq "GNSS_ROS2/src/slam/launch/(mapping_.*\\.(py|launch)|.*launch\\.py)" "${LOG_DIR}/fast_livo_launch_and_config_candidates.txt"; then
  fast_livo_launch_candidates_found=YES
fi

# FAST-LIVO launch files depend on live lidar/camera topics and may start image republish/RViz helpers.
# P5 does not autostart them without user confirmation and sensor-readiness evidence.
safe_fast_livo_autostart_possible=NO
recommended=P5_BLOCKED
if [ "${usable_rosbag_found}" = "YES" ]; then
  recommended=ROSBAG
elif [ "${fast_livo_launch_candidates_found}" = "YES" ]; then
  recommended=EXTERNAL_FAST_LIVO
fi

{
  echo "rosbag_available=${rosbag_available}"
  echo "usable_rosbag_found=${usable_rosbag_found}"
  echo "selected_rosbag=${selected_rosbag}"
  echo "fast_livo_launch_candidates_found=${fast_livo_launch_candidates_found}"
  echo "safe_fast_livo_autostart_possible=${safe_fast_livo_autostart_possible}"
  echo "recommended_p5_source_mode=${recommended}"
} > "${STATUS}"
cat "${STATUS}"

