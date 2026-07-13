#!/usr/bin/env bash
set -euo pipefail
ROOT=${ROOT:-/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping}
STATE_DIR="$ROOT/host_runtime/p13c/state"
mkdir -p "$STATE_DIR"
used_file="$STATE_DIR/used_domains.txt"
: > "$used_file"

for env in /proc/[0-9]*/environ; do
  [ -r "$env" ] || continue
  cmd=$(tr '\0' ' ' < "${env/environ/cmdline}" 2>/dev/null || true)
  if [[ "$cmd" =~ ros2|python|fast_livo|planner|explore|raytrace|tf_bridge|rviz|rqt ]]; then
    tr '\0' '\n' < "$env" 2>/dev/null | awk -F= '$1=="ROS_DOMAIN_ID"{print $2}' >> "$used_file" || true
  fi
done

selected=""
for id in $(seq 190 220); do
  if ! grep -qx "$id" "$used_file"; then
    selected="$id"
    break
  fi
done

if [ -z "$selected" ]; then
  echo "NO_FREE_DOMAIN_IN_190_220" >&2
  exit 2
fi

cat > "$STATE_DIR/runtime.env" <<EOF
ROOT=$ROOT
ROS_DOMAIN_ID=$selected
ROS_LOCALHOST_ONLY=1
RMW_IMPLEMENTATION=rmw_fastrtps_cpp
FASTDDS_BUILTIN_TRANSPORTS=UDPv4
FASTRTPS_DEFAULT_PROFILES_FILE=$ROOT/config/p13_fastdds_udp_only.xml
FAST_LIVO_BAG=$ROOT/derived_rosbags/rosbag2_v6_fast_livo_p10_v6_p10_20260710_212013
SOURCE_BAG=$ROOT/rosbag2_2026_06_26-11_03_11
FAST_LIVO_WS=$ROOT/fast_livo_reprocess_ws
MERGE_WS=$ROOT/merge_mapping_ws
EXPLORE_WS=$ROOT/p10_explore_ws
EOF

cat "$STATE_DIR/runtime.env"
