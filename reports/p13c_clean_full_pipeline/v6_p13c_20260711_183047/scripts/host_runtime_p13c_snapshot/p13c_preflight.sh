#!/usr/bin/env bash
set -euo pipefail
ROOT=${ROOT:-/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping}
"$ROOT/host_runtime/p13c/p13c_select_isolated_domain.sh" >/dev/null
source "$ROOT/host_runtime/p13c/p13c_env.sh"
ros2 daemon stop >/dev/null 2>&1 || true
ros2 daemon start >/dev/null 2>&1 || true
echo "P13C_PREFLIGHT"
echo "ROS_DOMAIN_ID=$ROS_DOMAIN_ID"
echo "ROS_LOCALHOST_ONLY=$ROS_LOCALHOST_ONLY"
echo "RMW_IMPLEMENTATION=$RMW_IMPLEMENTATION"
test -d "$FAST_LIVO_BAG"
test -d "$SOURCE_BAG"
ros2 bag info "$FAST_LIVO_BAG" >/dev/null
ros2 pkg executables p12_canonical_map_tools | grep -q p12_ground_raytrace_projector
ros2 pkg executables nav2_planner | grep -q planner_server
ros2 pkg executables explore_lite >/dev/null
count=$(ROS2CLI_DISABLE_DAEMON=1 ros2 node list 2>/dev/null | grep -E '/p13c/(ground_tf_bridge|raytrace_projector|planner_server|explore_goal_guard|explore_lite|cmd_vel_monitor|runtime_monitor)' | wc -l)
echo "duplicate_critical_node_count=$count"
if [ "$count" -ne 0 ]; then
  exit 2
fi
echo "P13C_PREFLIGHT=PASS"
