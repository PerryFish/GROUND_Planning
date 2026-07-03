#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LATEST="${ROOT}/test-log/latest"
RUN_DIR="${GROUND_EXPLORE_RUN_DIR:-${LATEST}}"
if [ -L "${RUN_DIR}" ]; then RUN_DIR="$(readlink -f "${RUN_DIR}")"; fi
mkdir -p "${RUN_DIR}/logs" "${ROOT}/config"
rm -f "${LATEST}"
ln -s "${RUN_DIR}" "${LATEST}"
SUMMARY="${RUN_DIR}/dynamic_params_v5_summary.md"

selected_robot_base_frame="${1:-${SELECTED_ROBOT_BASE_FRAME:-}}"
if [ -z "${selected_robot_base_frame}" ] || [ "${selected_robot_base_frame}" = "AUTO" ]; then
  selected_robot_base_frame="$(grep -h '^selected_robot_base_frame=' "${RUN_DIR}/tf_frame_discovery_v5_summary.md" 2>/dev/null | tail -1 | cut -d= -f2-)"
fi
[ -n "${selected_robot_base_frame}" ] || selected_robot_base_frame=base_footprint
map_frame="${MAP_FRAME:-map}"
odom_frame="${ODOM_FRAME:-odom}"

SLAM_OUT="${ROOT}/config/slam_toolbox_v5_dynamic.yaml"
NAV2_OUT="${ROOT}/config/nav2_v5_dynamic_params.yaml"
EXPLORE_OUT="${ROOT}/config/explore_lite_v5_dynamic.yaml"
NAV2_SRC="/opt/ros/humble/share/nav2_bringup/params/nav2_params.yaml"

cat >"${SLAM_OUT}" <<EOF
slam_toolbox:
  ros__parameters:
    use_sim_time: true
    map_frame: ${map_frame}
    odom_frame: ${odom_frame}
    base_frame: ${selected_robot_base_frame}
    scan_topic: /scan
    mode: mapping
    debug_logging: false
    throttle_scans: 1
    transform_publish_period: 0.02
    map_update_interval: 1.0
    resolution: 0.05
    max_laser_range: 12.0
EOF

if [ -r "${NAV2_SRC}" ]; then
  cp "${NAV2_SRC}" "${NAV2_OUT}"
else
  : >"${NAV2_OUT}"
fi
{
  echo
  echo "# V5 dynamic overrides"
  echo "controller_server:"
  echo "  ros__parameters:"
  echo "    use_sim_time: true"
  echo "    robot_base_frame: ${selected_robot_base_frame}"
  echo "planner_server:"
  echo "  ros__parameters:"
  echo "    use_sim_time: true"
  echo "    GridBased:"
  echo "      allow_unknown: true"
  echo "local_costmap:"
  echo "  local_costmap:"
  echo "    ros__parameters:"
  echo "      use_sim_time: true"
  echo "      robot_base_frame: ${selected_robot_base_frame}"
  echo "global_costmap:"
  echo "  global_costmap:"
  echo "    ros__parameters:"
  echo "      use_sim_time: true"
  echo "      robot_base_frame: ${selected_robot_base_frame}"
  echo "bt_navigator:"
  echo "  ros__parameters:"
  echo "    use_sim_time: true"
} >>"${NAV2_OUT}"

cat >"${EXPLORE_OUT}" <<EOF
explore_node:
  ros__parameters:
    use_sim_time: true
    robot_base_frame: ${selected_robot_base_frame}
    global_frame: ${map_frame}
    return_to_init: false
    costmap_topic: /global_costmap/costmap
    costmap_updates_topic: /global_costmap/costmap_updates
    visualize: true
    planner_frequency: 0.2
    progress_timeout: 60.0
    potential_scale: 3.0
    orientation_scale: 0.0
    gain_scale: 1.0
    transform_tolerance: 1.0
    min_frontier_size: 0.5
EOF

slam_params_created="$([ -s "${SLAM_OUT}" ] && echo PASS || echo FAIL)"
nav2_params_created="$([ -s "${NAV2_OUT}" ] && echo PASS || echo FAIL)"
explore_params_created="$([ -s "${EXPLORE_OUT}" ] && echo PASS || echo FAIL)"
nav2_allow_unknown="$(grep -q 'allow_unknown: true' "${NAV2_OUT}" 2>/dev/null && echo PASS || echo FAIL)"
dynamic_params_v5=FAIL
if [ "${slam_params_created}" = "PASS" ] && [ "${nav2_params_created}" = "PASS" ] && [ "${explore_params_created}" = "PASS" ] && [ "${nav2_allow_unknown}" = "PASS" ]; then
  dynamic_params_v5=PASS
fi

cat >"${SUMMARY}" <<EOF
# Dynamic Params V5 Summary

Generated: $(date -Is)
selected_robot_base_frame=${selected_robot_base_frame}
slam_params=${SLAM_OUT}
nav2_params=${NAV2_OUT}
explore_params=${EXPLORE_OUT}
slam_params_created=${slam_params_created}
nav2_params_created=${nav2_params_created}
explore_params_created=${explore_params_created}
nav2_allow_unknown=${nav2_allow_unknown}
dynamic_params_v5=${dynamic_params_v5}
EOF
cat "${SUMMARY}"
