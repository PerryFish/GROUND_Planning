#!/usr/bin/env bash
set -euo pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4_merge_Mapping"
LOG_DIR="${ROOT}/merge_mapping_analysis/p2_runtime/logs"
mkdir -p "${LOG_DIR}"
LOG="${LOG_DIR}/run_p2_bag_replay_probe.log"
STATUS="${LOG_DIR}/bag_replay_status.env"
exec > >(tee "${LOG}") 2>&1
echo "P2 bag replay probe started: $(date -Is)"

mapfile -t candidates < <(find "${ROOT}" -path '*/build' -prune -o -path '*/install' -prune -o -path '*/log' -prune -o \( -name metadata.yaml -o -name metadata.yml \) -print | sed 's#/metadata.ya\\?ml$##' | sort -u)
if [ "${#candidates[@]}" -eq 0 ]; then
  echo "rosbag_available=NO" | tee "${STATUS}"
  exit 0
fi
echo "rosbag_available=YES" > "${STATUS}"
for bag in "${candidates[@]}"; do
  echo "## BAG ${bag}"
  set +e
  ros2 bag info "${bag}" > "${LOG_DIR}/bag_info_$(basename "${bag}").txt" 2>&1
  rc=$?
  set -e
  echo "bag_info_rc=${rc}"
  if [ "${rc}" -eq 0 ]; then
    cat "${LOG_DIR}/bag_info_$(basename "${bag}").txt"
  fi
done
echo "rosbag_replay_used=NO_P2_SCRIPT_ONLY_LISTED_CANDIDATES" >> "${STATUS}"
