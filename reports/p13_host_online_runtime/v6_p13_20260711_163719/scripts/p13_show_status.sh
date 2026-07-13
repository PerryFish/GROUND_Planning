#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
source "$SCRIPT_DIR/p13_host_env.sh"

echo "P13_STATUS"
echo "ROOT=$ROOT"
echo "REPORT_ROOT=$REPORT_ROOT"
echo "LATEST_REPORT_DIR=$(cat "$REPORT_ROOT/LATEST_REPORT_PATH.txt" 2>/dev/null || echo NONE)"
echo "ROS_DOMAIN_ID=$ROS_DOMAIN_ID"
echo "RMW_IMPLEMENTATION=$RMW_IMPLEMENTATION"
echo "ROS_LOCALHOST_ONLY=$ROS_LOCALHOST_ONLY"
echo "P13 nodes:"
ROS2CLI_DISABLE_DAEMON=1 ros2 node list 2>/dev/null | grep -E 'p13|p12|planner|explore|ground_tf|bag' || true
echo "Topics:"
ROS2CLI_DISABLE_DAEMON=1 ros2 topic list 2>/dev/null | grep -E '^/(map|tf|tf_static|ground|p13|p12|cmd_vel|compute_path|navigate)' || true
