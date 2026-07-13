#!/usr/bin/env bash
set -euo pipefail
ROOT=${ROOT:-/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping}
"$ROOT/host_runtime/p13c/p13c_select_isolated_domain.sh" >/dev/null
source "$ROOT/host_runtime/p13c/p13c_env.sh"
# shellcheck disable=SC1091
source "$ROOT/host_runtime/p13c/p13c_common.sh"
PREFLIGHT_REPORT_DIR=${PREFLIGHT_REPORT_DIR:-$ROOT/reports/p13c_clean_full_pipeline/preflight}
mkdir -p "$PREFLIGHT_REPORT_DIR/evidence"
ros2 daemon stop >/dev/null 2>&1 || true
ros2 daemon start >/dev/null 2>&1 || true
echo "P13C_PREFLIGHT"
echo "ROS_DOMAIN_ID=$ROS_DOMAIN_ID"
echo "ROS_LOCALHOST_ONLY=$ROS_LOCALHOST_ONLY"
echo "RMW_IMPLEMENTATION=$RMW_IMPLEMENTATION"
test -d "$FAST_LIVO_BAG"
test -d "$SOURCE_BAG"
timeout 30s ros2 bag info "$FAST_LIVO_BAG" >/dev/null
ros2 pkg executables p12_canonical_map_tools | grep -q p12_ground_raytrace_projector
ros2 pkg executables nav2_planner | grep -q planner_server
ros2 pkg executables explore_lite >/dev/null
if probe_result=$(p13c_duplicate_probe "$PREFLIGHT_REPORT_DIR"); then
  read -r critical_count duplicate_name_count <<< "$probe_result"
else
  exit $?
fi
echo "initial_critical_node_count=$critical_count"
echo "duplicate_critical_node_name_count=$duplicate_name_count"
if [ "$duplicate_name_count" -ne 0 ]; then
  echo "DUPLICATE_P13C_NODE_NAMES"
  exit 2
fi
if [ "$critical_count" -ne 0 ]; then
  echo "RESIDUAL_P13C_GRAPH"
  exit 2
fi
p13c_stale_planner_precheck "$PREFLIGHT_REPORT_DIR" || exit $?
echo "P13C_PREFLIGHT=PASS"
