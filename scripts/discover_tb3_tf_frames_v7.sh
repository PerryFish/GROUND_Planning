#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LATEST="${ROOT}/test-log/latest"
RUN_DIR="${GROUND_EXPLORE_RUN_DIR:-${LATEST}}"
if [ -L "${RUN_DIR}" ]; then RUN_DIR="$(readlink -f "${RUN_DIR}")"; fi
mkdir -p "${RUN_DIR}/logs" "${RUN_DIR}/summaries"
rm -f "${LATEST}"
ln -s "${RUN_DIR}" "${LATEST}"

SUMMARY="${RUN_DIR}/tf_frame_discovery_v7_summary.md"
RAW_TF="${RUN_DIR}/tf_raw_v7.txt"
RAW_STATIC="${RUN_DIR}/tf_static_raw_v7.txt"
MATRIX="${RUN_DIR}/tf_frame_discovery_v7_matrix.md"

# shellcheck disable=SC1091
source "${ROOT}/scripts/env_ground_explore_host_final.sh" >"${RUN_DIR}/logs/tf_discovery_v7_env.log" 2>&1 || true
export HOME="/home/nuaa"

timeout 10 ros2 topic echo /tf >"${RAW_TF}" 2>&1 || true
timeout 10 ros2 topic echo /tf_static >"${RAW_STATIC}" 2>&1 || true
timeout 20 ros2 run tf2_tools view_frames --ros-args --log-level error >"${RUN_DIR}/logs/tf2_view_frames_v7.log" 2>&1 || true
find . -maxdepth 1 \( -name 'frames*.pdf' -o -name 'frames*.yaml' \) -mmin -2 -exec cp -a {} "${RUN_DIR}/" \; 2>/dev/null || true

tf_ok() {
  local parent="$1" child="$2" safe_parent safe_child log
  safe_parent="$(printf '%s' "${parent}" | tr '/:' '__')"
  safe_child="$(printf '%s' "${child}" | tr '/:' '__')"
  log="${RUN_DIR}/logs/tf_echo_v7_${safe_parent}_to_${safe_child}.log"
  timeout 12 ros2 run tf2_ros tf2_echo "${parent}" "${child}" >"${log}" 2>&1 && grep -q "Translation:" "${log}"
}

map_odom_tf=FAIL
tf_ok map odom && map_odom_tf=PASS

base_candidates="base_footprint base_link base_scan turtlebot3_waffle/base_footprint turtlebot3_waffle/base_link turtlebot3_waffle/base_scan"
best_base=NONE
best_reason=UNKNOWN
tf_chain_ready=FAIL
odom_base_footprint_tf=FAIL
odom_base_link_tf=FAIL
map_base_footprint_tf=FAIL
map_base_link_tf=FAIL
base_footprint_base_link_tf=FAIL
base_link_base_scan_tf=FAIL

: >"${MATRIX}"
for base in ${base_candidates}; do
  odom_result=FAIL
  map_result=FAIL
  tf_ok odom "${base}" && odom_result=PASS
  tf_ok map "${base}" && map_result=PASS
  {
    echo "base_candidate=${base}"
    echo "odom_to_base=${odom_result}"
    echo "map_to_base=${map_result}"
    echo
  } >>"${MATRIX}"
  case "${base}" in
    base_footprint)
      odom_base_footprint_tf="${odom_result}"
      map_base_footprint_tf="${map_result}"
      ;;
    base_link)
      odom_base_link_tf="${odom_result}"
      map_base_link_tf="${map_result}"
      ;;
  esac
done

tf_ok base_footprint base_link && base_footprint_base_link_tf=PASS
tf_ok base_link base_scan && base_link_base_scan_tf=PASS

if [ "${map_base_footprint_tf}" = "PASS" ]; then
  best_base=base_footprint
  tf_chain_ready=PASS
  best_reason=MAP_BASE_READY
elif [ "${map_base_link_tf}" = "PASS" ]; then
  best_base=base_link
  tf_chain_ready=PASS
  best_reason=MAP_BASE_READY
elif [ "${map_odom_tf}" = "PASS" ] && [ "${odom_base_footprint_tf}" = "PASS" ]; then
  best_base=base_footprint
  tf_chain_ready=PASS
  best_reason=MAP_ODOM_AND_ODOM_BASE_READY
elif [ "${map_odom_tf}" = "PASS" ] && [ "${odom_base_link_tf}" = "PASS" ]; then
  best_base=base_link
  tf_chain_ready=PASS
  best_reason=MAP_ODOM_AND_ODOM_BASE_READY
elif [ "${odom_base_footprint_tf}" = "PASS" ]; then
  best_base=base_footprint
  tf_chain_ready=PARTIAL
  best_reason=MAP_ODOM_TF_MISSING
elif [ "${odom_base_link_tf}" = "PASS" ]; then
  best_base=base_link
  tf_chain_ready=PARTIAL
  best_reason=MAP_ODOM_TF_MISSING
elif [ "${base_footprint_base_link_tf}" = "FAIL" ] && timeout 5 ros2 topic list 2>/dev/null | grep -Fxq /robot_description; then
  best_reason=BASE_STATIC_TF_MISSING
else
  best_reason=ODOM_BASE_TF_MISSING
fi

cat >"${SUMMARY}" <<EOF
# TF Frame Discovery V7 Summary

Generated: $(date -Is)
map_odom_tf=${map_odom_tf}
odom_base_footprint_tf=${odom_base_footprint_tf}
odom_base_link_tf=${odom_base_link_tf}
map_base_footprint_tf=${map_base_footprint_tf}
map_base_link_tf=${map_base_link_tf}
base_footprint_base_link_tf=${base_footprint_base_link_tf}
base_link_base_scan_tf=${base_link_base_scan_tf}
selected_robot_base_frame=${best_base}
tf_chain_ready=${tf_chain_ready}
tf_root_cause=${best_reason}
raw_tf=${RAW_TF}
raw_tf_static=${RAW_STATIC}
matrix=${MATRIX}
EOF
cat "${SUMMARY}"
