#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LATEST="${ROOT}/test-log/latest"
RUN_DIR="${GROUND_EXPLORE_RUN_DIR:-${LATEST}}"
if [ -L "${RUN_DIR}" ]; then RUN_DIR="$(readlink -f "${RUN_DIR}")"; fi
mkdir -p "${RUN_DIR}/logs" "${RUN_DIR}/summaries" "${RUN_DIR}/ros-log"
rm -f "${LATEST}"
ln -s "${RUN_DIR}" "${LATEST}"
SUMMARY="${RUN_DIR}/rviz_only_v3_summary.md"
RVIZ_CFG="${ROOT}/rviz/ground_explore_v4_visual.rviz"

# shellcheck disable=SC1091
source "${ROOT}/scripts/env_ground_explore_host_final.sh" >"${RUN_DIR}/logs/rviz_only_v3_env.log" 2>&1 || true
export HOME="/home/nuaa"
export ROS_LOG_DIR="${RUN_DIR}/ros-log"

topic_exists() { timeout 5 ros2 topic list 2>/dev/null | grep -Fxq "$1"; }
tf_ok() {
  local parent="$1" child="$2" log="${RUN_DIR}/logs/rviz_only_tf_${parent}_${child}.log"
  timeout 6 ros2 run tf2_ros tf2_echo "${parent}" "${child}" >"${log}" 2>&1 && grep -q "Translation:" "${log}"
}

rviz_started=FAIL
rviz_crash=NO
fixed_frame_map_ok=FAIL
map_display_ok=FAIL
robotmodel_likely_visible=FAIL
tf_warnings="UNKNOWN"

if [ -r "${RVIZ_CFG}" ]; then
  rviz2 -d "${RVIZ_CFG}" >"${RUN_DIR}/logs/rviz_only_v3.log" 2>&1 &
  echo "$!" >"${RUN_DIR}/rviz_only_v3.pid"
  sleep 20
  if pgrep -x rviz2 >/dev/null 2>&1; then rviz_started=PASS; fi
  if ! kill -0 "$(cat "${RUN_DIR}/rviz_only_v3.pid" 2>/dev/null || echo 0)" >/dev/null 2>&1; then rviz_crash=YES; fi
  rg -qi "segmentation fault|exit code -11|process has died" "${RUN_DIR}/logs/rviz_only_v3.log" 2>/dev/null && rviz_crash=YES
fi

if topic_exists /map && tf_ok map base_footprint; then fixed_frame_map_ok=PASS; fi
if topic_exists /map; then map_display_ok=PASS; fi
if topic_exists /robot_description && tf_ok base_footprint base_link; then robotmodel_likely_visible=PASS; fi
if [ "${fixed_frame_map_ok}" = "PASS" ] && [ "${robotmodel_likely_visible}" = "PASS" ]; then
  tf_warnings="NONE_EXPECTED"
elif [ "${fixed_frame_map_ok}" = "FAIL" ]; then
  tf_warnings="map_to_base_tf_missing_or_unstable"
else
  tf_warnings="robot_model_fixed_tf_missing_or_unstable"
fi

rviz_only_v3=FAIL
if [ "${rviz_started}" = "PASS" ] && [ "${rviz_crash}" = "NO" ] && [ "${fixed_frame_map_ok}" = "PASS" ]; then
  rviz_only_v3=PASS
elif [ "${rviz_started}" = "PASS" ]; then
  rviz_only_v3=PARTIAL
fi

cat >"${SUMMARY}" <<EOF
# RViz Only V3 Summary

Generated: $(date -Is)

rviz_started=${rviz_started}
rviz_crash=${rviz_crash}
fixed_frame_map_ok=${fixed_frame_map_ok}
map_display_ok=${map_display_ok}
robotmodel_likely_visible=${robotmodel_likely_visible}
tf_warnings=${tf_warnings}
rviz_only_v3=${rviz_only_v3}
EOF
cat "${SUMMARY}"
