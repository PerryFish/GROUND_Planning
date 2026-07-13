#!/usr/bin/env bash
set -euo pipefail

export ROOT=${ROOT:-/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping}
export SOURCE_BAG=${SOURCE_BAG:-$ROOT/rosbag2_2026_06_26-11_03_11}
export FAST_LIVO_BAG=${FAST_LIVO_BAG:-$ROOT/derived_rosbags/rosbag2_v6_fast_livo_p10_v6_p10_20260710_212013}
export FAST_LIVO_WS=${FAST_LIVO_WS:-$ROOT/fast_livo_reprocess_ws}
export MERGE_WS=${MERGE_WS:-$ROOT/merge_mapping_ws}
export EXPLORE_WS=${EXPLORE_WS:-$ROOT/p10_explore_ws}
export HOST_BUNDLE=${HOST_BUNDLE:-$ROOT/host_runtime/p13}
export REPORT_ROOT=${REPORT_ROOT:-$ROOT/reports/p13_host_online_runtime}
export ROS_DOMAIN_ID=${ROS_DOMAIN_ID:-186}
export ROS_LOCALHOST_ONLY=1
export RMW_IMPLEMENTATION=${RMW_IMPLEMENTATION:-rmw_fastrtps_cpp}
export FASTDDS_BUILTIN_TRANSPORTS=UDPv4
export FASTRTPS_DEFAULT_PROFILES_FILE=${FASTRTPS_DEFAULT_PROFILES_FILE:-$ROOT/config/p13_fastdds_udp_only.xml}

set +u
source /opt/ros/humble/setup.bash
source "$FAST_LIVO_WS/install/setup.bash" 2>/dev/null || true
source "$MERGE_WS/install/setup.bash" 2>/dev/null || true
source "$EXPLORE_WS/install/setup.bash" 2>/dev/null || true
set -u

mkdir -p "$REPORT_ROOT"
