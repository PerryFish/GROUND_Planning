#!/usr/bin/env bash
set -u

ROOT="/home/nuaa/ZHY/Ground_Explore_v4_merge_Mapping"
OUT_DIR="$ROOT/merge_mapping_analysis/real_data_requirements_audit"
OUT="$OUT_DIR/RAW_SENSOR_BAG_VALIDATION.md"
mkdir -p "$OUT_DIR"

BAG="${RAW_SENSOR_BAG:-}"
required=(/livox/lidar /livox/imu /tf /tf_static)
bag_info=""
usable_debug="NO"
missing=""

if [ -z "$BAG" ]; then
  bag_info="RAW_SENSOR_BAG environment variable is not set."
elif [ ! -e "$BAG" ]; then
  bag_info="RAW_SENSOR_BAG does not exist: $BAG"
elif command -v ros2 >/dev/null 2>&1; then
  bag_info="$(timeout 30s ros2 bag info "$BAG" 2>&1 || true)"
else
  bag_info="ros2 command not found."
fi

for topic in "${required[@]}"; do
  if ! grep -Fq "$topic" <<< "$bag_info"; then
    missing="${missing}${missing:+,}$topic"
  fi
done

if [ -n "$BAG" ] && [ -e "$BAG" ] && [ -z "$missing" ]; then
  usable_debug="YES"
fi

cat > "$OUT" <<EOF
# Raw Sensor Bag Validation

RAW_SENSOR_BAG_VALIDATION
raw_sensor_bag=${BAG:-UNSET}
required_topics=/livox/lidar,/livox/imu,/tf,/tf_static
missing_topics=${missing:-NONE}
raw_sensor_bag_usable_for_fast_livo_debug=$usable_debug
raw_sensor_bag_usable_for_planner_adapter_directly=NO
final_status=$([ "$usable_debug" = "YES" ] && printf PASS || printf FAIL)

## ros2 bag info

\`\`\`text
$bag_info
\`\`\`
EOF

printf '%s\n' "$OUT"
