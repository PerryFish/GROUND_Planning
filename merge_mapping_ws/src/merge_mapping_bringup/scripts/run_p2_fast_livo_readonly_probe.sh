#!/usr/bin/env bash
set -euo pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4_merge_Mapping"
LOG_DIR="${ROOT}/merge_mapping_analysis/p2_runtime/logs"
mkdir -p "${LOG_DIR}"
LOG="${LOG_DIR}/run_p2_fast_livo_readonly_probe.log"
STATUS="${LOG_DIR}/fast_livo_readonly_status.env"
exec > >(tee "${LOG}") 2>&1
echo "P2 FAST-LIVO readonly probe started: $(date -Is)"
echo "fast_livo_readonly_started=NO" > "${STATUS}"
echo "This script does not guess or start FAST-LIVO automatically."
echo "Candidate FAST-LIVO launch files:"
find "${ROOT}/_analysis/localization_mapping_extract/GNSS_ROS2/src/slam/launch" -maxdepth 1 -type f \( -name '*.launch' -o -name '*.launch.py' \) -print | sort | tee "${LOG_DIR}/fast_livo_candidate_launch_files.txt" || true
echo "fast_livo_launch_candidates=$(wc -l < "${LOG_DIR}/fast_livo_candidate_launch_files.txt" 2>/dev/null || echo 0)" >> "${STATUS}"
