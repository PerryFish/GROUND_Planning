#!/usr/bin/env bash
set -euo pipefail

ROOT=${ROOT:-/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping}
REPORT_DIR=${REPORT_DIR:-$(cat "$ROOT/reports/p13_host_online_runtime/LATEST_REPORT_PATH.txt" 2>/dev/null || true)}
REPORT_DIR=${REPORT_DIR:-$ROOT/reports/p13_host_online_runtime/manual_probe}
LOG_DIR="$REPORT_DIR/logs"
EVIDENCE_DIR="$REPORT_DIR/evidence"
STATE_DIR="$ROOT/host_runtime/p13/state"
mkdir -p "$LOG_DIR" "$EVIDENCE_DIR" "$STATE_DIR"

set +u
source /opt/ros/humble/setup.bash
set -u

DOMAIN_ID=${ROS_DOMAIN_ID:-186}
export ROS_DOMAIN_ID="$DOMAIN_ID"
export ROS_LOCALHOST_ONLY=1

run_probe() {
  local label="$1"
  local rmw="$2"
  local log="$LOG_DIR/dds_probe_${label}.log"
  export RMW_IMPLEMENTATION="$rmw"
  export FASTDDS_BUILTIN_TRANSPORTS=UDPv4
  echo "DDS_PROBE label=$label rmw=$rmw domain=$ROS_DOMAIN_ID localhost=$ROS_LOCALHOST_ONLY" | tee "$log"
  ROS2CLI_DISABLE_DAEMON=1 timeout 8 ros2 topic list >> "$log" 2>&1 && return 0
  return 1
}

result="FAIL"
selected_rmw=""

if run_probe "fastrtps_udpv4" "rmw_fastrtps_cpp"; then
  result="PASS"
  selected_rmw="rmw_fastrtps_cpp"
elif ldconfig -p 2>/dev/null | grep -q 'librmw_cyclonedds_cpp' || ls /opt/ros/humble/lib/librmw_cyclonedds_cpp.so >/dev/null 2>&1; then
  if run_probe "cyclonedds" "rmw_cyclonedds_cpp"; then
    result="PASS"
    selected_rmw="rmw_cyclonedds_cpp"
  fi
fi

if grep -RqiE 'Error creating socket: Operation not permitted|User transport failed to register|Operation not permitted' "$LOG_DIR"/dds_probe_*.log 2>/dev/null; then
  result="CODEX_RESTRICTED_SANDBOX"
fi

{
  echo "dds_socket_probe_result=$result"
  echo "selected_rmw=$selected_rmw"
  echo "ros_domain_id=$ROS_DOMAIN_ID"
  echo "ros_localhost_only=$ROS_LOCALHOST_ONLY"
  if [ "$result" = "CODEX_RESTRICTED_SANDBOX" ]; then
    echo "execution_environment=CODEX_RESTRICTED_SANDBOX"
    echo "host_execution_required=YES"
  elif [ "$result" = "PASS" ]; then
    echo "execution_environment=ROS_HOST_CAPABLE"
    echo "host_execution_required=NO"
  else
    echo "execution_environment=ROS_GRAPH_PROBE_FAILED"
    echo "host_execution_required=YES"
  fi
} | tee "$EVIDENCE_DIR/dds_socket_probe.env"
cp "$EVIDENCE_DIR/dds_socket_probe.env" "$STATE_DIR/preflight.env"

if [ "$result" = "PASS" ]; then
  exit 0
fi
exit 2
