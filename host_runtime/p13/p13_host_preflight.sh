#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
source "$SCRIPT_DIR/p13_host_env.sh"

TS=$(date +%Y%m%d_%H%M%S)
REPORT_DIR=${REPORT_DIR:-$REPORT_ROOT/v6_p13_host_$TS}
LOG_DIR="$REPORT_DIR/logs"
EVIDENCE_DIR="$REPORT_DIR/evidence"
CONFIG_DIR="$REPORT_DIR/config"
SCRIPT_OUT_DIR="$REPORT_DIR/scripts"
STATE_DIR="$HOST_BUNDLE/state"
mkdir -p "$LOG_DIR" "$EVIDENCE_DIR" "$CONFIG_DIR" "$SCRIPT_OUT_DIR"
printf '%s\n' "$REPORT_DIR" > "$REPORT_ROOT/LATEST_REPORT_PATH.txt"
cp "$ROOT/config/p13_fastdds_udp_only.xml" "$CONFIG_DIR/p13_fastdds_udp_only.xml"
cp "$SCRIPT_DIR"/*.sh "$SCRIPT_OUT_DIR/" 2>/dev/null || true

STATUS="$REPORT_DIR/01_host_preflight.md"
: > "$STATUS"
failures=0

check() {
  local name="$1"
  shift
  if "$@" > "$LOG_DIR/preflight_${name}.log" 2>&1; then
    echo "- $name: PASS" | tee -a "$STATUS"
  else
    echo "- $name: FAIL" | tee -a "$STATUS"
    failures=$((failures + 1))
  fi
}

{
  echo "# P13 Host Preflight"
  echo
  echo "report_dir=$REPORT_DIR"
  echo "root=$ROOT"
  echo "ros_domain_id=$ROS_DOMAIN_ID"
  echo "rmw=$RMW_IMPLEMENTATION"
  echo
} >> "$STATUS"

check ros_humble bash -lc "test -f /opt/ros/humble/setup.bash && ros2 --help"
check rosbag_fast_livo bash -lc "test -d '$FAST_LIVO_BAG' && ros2 bag info '$FAST_LIVO_BAG'"
check rosbag_source bash -lc "test -d '$SOURCE_BAG' && ros2 bag info '$SOURCE_BAG'"
check fast_livo_setup bash -lc "test -f '$FAST_LIVO_WS/install/setup.bash'"
check merge_setup bash -lc "test -f '$MERGE_WS/install/setup.bash'"
check explore_setup bash -lc "test -f '$EXPLORE_WS/install/setup.bash' || true"
check p12_projector bash -lc "ros2 pkg executables p12_canonical_map_tools | grep p12_ground_raytrace_projector"
check nav2_planner bash -lc "ros2 pkg executables nav2_planner | grep planner_server"
check nav2_lifecycle bash -lc "ros2 lifecycle -h"
check explore_lite bash -lc "ros2 pkg executables explore_lite || true"
check disk_space bash -lc "df -BG '$ROOT' | awk 'NR==2 {gsub(/G/,\"\",\$4); exit !(\$4>=10)}'"

if [ -d "$REPORT_ROOT" ] && find "$REPORT_ROOT" -path '*/pids/pid_manifest.csv' -print -quit | grep -q .; then
  echo "- residual_p13_pid_manifest: WARN_CHECK_WITH_p13_stop_owned" | tee -a "$STATUS"
else
  echo "- residual_p13_pid_manifest: PASS" | tee -a "$STATUS"
fi

if "$SCRIPT_DIR/p13_dds_socket_probe.sh" > "$LOG_DIR/preflight_dds_probe.log" 2>&1; then
  echo "- dds_socket: PASS" | tee -a "$STATUS"
else
  echo "- dds_socket: FAIL" | tee -a "$STATUS"
  failures=$((failures + 1))
fi
cat "$EVIDENCE_DIR/dds_socket_probe.env" >> "$STATUS" 2>/dev/null || true
mkdir -p "$STATE_DIR"
cp "$EVIDENCE_DIR/dds_socket_probe.env" "$STATE_DIR/preflight.env" 2>/dev/null || true

if [ "$failures" -eq 0 ]; then
  echo "HOST_PREFLIGHT=PASS" | tee -a "$STATUS"
  exit 0
fi

echo "HOST_PREFLIGHT=FAIL failures=$failures" | tee -a "$STATUS"
exit 2
