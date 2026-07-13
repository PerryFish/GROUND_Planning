#!/usr/bin/env bash
set -euo pipefail
ROOT=${ROOT:-/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping}
RUNTIME_ENV=${RUNTIME_ENV:-$ROOT/host_runtime/p13c/state/runtime.env}
if [ ! -f "$RUNTIME_ENV" ]; then
  "$ROOT/host_runtime/p13c/p13c_select_isolated_domain.sh" >/dev/null
fi
set -a
source "$RUNTIME_ENV"
set +a
export ROS_DOMAIN_ID ROS_LOCALHOST_ONLY RMW_IMPLEMENTATION FASTDDS_BUILTIN_TRANSPORTS FASTRTPS_DEFAULT_PROFILES_FILE
set +u
source /opt/ros/humble/setup.bash
source "$FAST_LIVO_WS/install/setup.bash" 2>/dev/null || true
source "$MERGE_WS/install/setup.bash" 2>/dev/null || true
source "$EXPLORE_WS/install/setup.bash" 2>/dev/null || true
set -u
