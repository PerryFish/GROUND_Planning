#!/usr/bin/env bash
set -euo pipefail
ROOT="/home/nuaa/ZHY/Ground_Explore_v4_merge_Mapping"
LOG_DIR="${ROOT}/merge_mapping_analysis/p5_real_runtime/logs"
mkdir -p "${LOG_DIR}"
STATUS="${LOG_DIR}/p5_topic_timing_qos_status.env"
{
  echo "topic_timing_qos_check=FAIL"
  echo "reason=NO_REAL_OR_REPLAY_DATA_SOURCE_RUNNING"
  echo "input_aft_mapped_to_init=FAIL"
  echo "input_cloud_registered=FAIL"
  echo "input_laser_map=FAIL"
  echo "input_map_status=FAIL"
  echo "input_path=NOT_AVAILABLE"
  echo "input_esdf_map=NOT_AVAILABLE"
  echo "output_bimodal_pointcloud=FAIL"
  echo "output_ground_odom=FAIL"
  echo "output_compat_odom=FAIL"
  echo "output_map=FAIL"
  echo "output_ground_map_2d=FAIL"
} > "${STATUS}"
cat "${STATUS}"

