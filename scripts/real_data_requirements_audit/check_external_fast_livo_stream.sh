#!/usr/bin/env bash
set -u

ROOT="/home/nuaa/ZHY/Ground_Explore_v4_merge_Mapping"
OUT_DIR="$ROOT/merge_mapping_analysis/real_data_requirements_audit"
OUT="$OUT_DIR/EXTERNAL_FAST_LIVO_STREAM_CHECK.md"
LOG_DIR="$OUT_DIR/external_fast_livo_stream_logs"
mkdir -p "$OUT_DIR" "$LOG_DIR"

run_ros() {
  local name="$1"
  shift
  if command -v ros2 >/dev/null 2>&1; then
    timeout 8s ros2 "$@" > "$LOG_DIR/$name.txt" 2>&1 || true
  else
    printf 'ros2 command not found\n' > "$LOG_DIR/$name.txt"
  fi
}

run_ros topic_list_t topic list -t
for topic in /aft_mapped_to_init /cloud_registered /Laser_map /map_status /tf /tf_static; do
  safe="${topic#/}"
  safe="${safe//\//_}"
  run_ros "info_${safe}" topic info "$topic"
done
for topic in /aft_mapped_to_init /cloud_registered /Laser_map; do
  safe="${topic#/}"
  safe="${safe//\//_}"
  if command -v ros2 >/dev/null 2>&1; then
    timeout 12s ros2 topic hz "$topic" > "$LOG_DIR/hz_${safe}.txt" 2>&1 || true
    timeout 12s ros2 topic echo "$topic" --once > "$LOG_DIR/echo_${safe}.txt" 2>&1 || true
  else
    printf 'ros2 command not found\n' > "$LOG_DIR/hz_${safe}.txt"
    printf 'ros2 command not found\n' > "$LOG_DIR/echo_${safe}.txt"
  fi
done

topic_available() {
  local topic="$1"
  if grep -Fq "$topic" "$LOG_DIR/topic_list_t.txt"; then
    printf YES
  else
    printf NO
  fi
}

aft="$(topic_available /aft_mapped_to_init)"
cloud="$(topic_available /cloud_registered)"
laser="$(topic_available /Laser_map)"
map_status="$(topic_available /map_status)"
tf="$(topic_available /tf)"
tf_static="$(topic_available /tf_static)"

missing=""
for pair in "/aft_mapped_to_init:$aft" "/cloud_registered:$cloud" "/Laser_map:$laser" "/map_status:$map_status" "/tf:$tf" "/tf_static:$tf_static"; do
  topic="${pair%%:*}"
  val="${pair##*:}"
  if [ "$val" != "YES" ]; then
    missing="${missing}${missing:+,}$topic"
  fi
done

if [ "$aft" = "YES" ] && [ "$cloud" = "YES" ] && [ "$laser" = "YES" ] && [ "$map_status" = "YES" ] && [ "$tf" = "YES" ] && [ "$tf_static" = "YES" ]; then
  external="YES"
  ready="YES"
  final="PASS"
elif [ "$aft" = "YES" ] || [ "$cloud" = "YES" ] || [ "$laser" = "YES" ] || [ "$map_status" = "YES" ]; then
  external="NO"
  ready="NO"
  final="PARTIAL"
else
  external="NO"
  ready="NO"
  final="FAIL"
fi

cat > "$OUT" <<EOF
# External FAST-LIVO Stream Check

EXTERNAL_FAST_LIVO_STREAM_CHECK
external_fast_livo_stream_available=$external
aft_mapped_to_init_available=$aft
cloud_registered_available=$cloud
laser_map_available=$laser
map_status_available=$map_status
tf_available=$tf
tf_static_available=$tf_static
ready_for_p5_external_fast_livo_rerun=$ready
main_missing_topics=${missing:-NONE}
final_status=$final

## Commands

All ROS2 checks used timeout wrappers. No topics were published by this script.

## Topic List

\`\`\`text
$(cat "$LOG_DIR/topic_list_t.txt")
\`\`\`

## Evidence Directory

$LOG_DIR
EOF

printf '%s\n' "$OUT"
