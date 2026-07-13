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
SUMMARY="${RUN_DIR}/tf_frame_discovery_v5_summary.md"

# shellcheck disable=SC1091
source "${ROOT}/scripts/env_ground_explore_host_final.sh" >"${RUN_DIR}/logs/tf_discovery_env.log" 2>&1 || true
export HOME="/home/nuaa"

timeout 6 ros2 topic echo /tf --once >"${RUN_DIR}/logs/tf_once_v5.log" 2>&1 || true
timeout 6 ros2 topic echo /tf_static --once >"${RUN_DIR}/logs/tf_static_once_v5.log" 2>&1 || true

tf_ok() {
  local parent="$1" child="$2" log="${RUN_DIR}/logs/tf_echo_${parent}_${child}_v5.log"
  timeout 7 ros2 run tf2_ros tf2_echo "${parent}" "${child}" >"${log}" 2>&1 && grep -q "Translation:" "${log}"
}

odom_base_footprint_tf="$(tf_ok odom base_footprint && echo PASS || echo FAIL)"
odom_base_link_tf="$(tf_ok odom base_link && echo PASS || echo FAIL)"
base_footprint_base_link_tf="$(tf_ok base_footprint base_link && echo PASS || echo FAIL)"
map_odom_tf="$(tf_ok map odom && echo PASS || echo FAIL)"
map_base_footprint_tf="$(tf_ok map base_footprint && echo PASS || echo FAIL)"
map_base_link_tf="$(tf_ok map base_link && echo PASS || echo FAIL)"

selected_robot_base_frame=NONE
tf_chain_ready=FAIL
root_cause="No odom/map to base TF chain is available."
if [ "${map_base_footprint_tf}" = "PASS" ]; then
  selected_robot_base_frame=base_footprint
  tf_chain_ready=PASS
  root_cause="map -> base_footprint TF is ready."
elif [ "${map_base_link_tf}" = "PASS" ]; then
  selected_robot_base_frame=base_link
  tf_chain_ready=PASS
  root_cause="map -> base_link TF is ready."
elif [ "${odom_base_footprint_tf}" = "PASS" ] && [ "${map_odom_tf}" = "PASS" ]; then
  selected_robot_base_frame=base_footprint
  tf_chain_ready=PASS
  root_cause="map -> odom and odom -> base_footprint are ready."
elif [ "${odom_base_link_tf}" = "PASS" ] && [ "${map_odom_tf}" = "PASS" ]; then
  selected_robot_base_frame=base_link
  tf_chain_ready=PASS
  root_cause="map -> odom and odom -> base_link are ready."
elif [ "${odom_base_footprint_tf}" = "PASS" ] || [ "${odom_base_link_tf}" = "PASS" ]; then
  root_cause="MAP_ODOM_TF_MISSING"
else
  root_cause="ODOM_BASE_TF_MISSING"
fi

cat >"${SUMMARY}" <<EOF
# TF Frame Discovery V5 Summary

Generated: $(date -Is)
odom_base_footprint_tf=${odom_base_footprint_tf}
odom_base_link_tf=${odom_base_link_tf}
base_footprint_base_link_tf=${base_footprint_base_link_tf}
map_odom_tf=${map_odom_tf}
map_base_footprint_tf=${map_base_footprint_tf}
map_base_link_tf=${map_base_link_tf}
selected_robot_base_frame=${selected_robot_base_frame}
tf_chain_ready=${tf_chain_ready}
root_cause=${root_cause}
EOF
cat "${SUMMARY}"
