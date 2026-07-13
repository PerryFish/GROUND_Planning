#!/usr/bin/env bash
set -u

ROOT="/home/nuaa/ZHY/Ground_Explore_v4_merge_Mapping"
OUT_DIR="$ROOT/merge_mapping_analysis/real_data_requirements_audit"
OUT="$OUT_DIR/EXISTING_ROSBAG_AUDIT.md"
mkdir -p "$OUT_DIR"

required_fast="/aft_mapped_to_init /cloud_registered /Laser_map /map_status /tf /tf_static"
required_raw="/livox/lidar /livox/imu /tf /tf_static"

candidate_file="$OUT_DIR/existing_rosbag_candidates.txt"
info_file="$OUT_DIR/existing_rosbag_info.txt"
: > "$candidate_file"
: > "$info_file"

find "$ROOT" \
  \( -path "$ROOT/build" -o -path "$ROOT/install" -o -path "$ROOT/log" \) -prune -o \
  \( -name metadata.yaml -o -name '*.db3' -o -name '*.mcap' \) -type f -print 2>/dev/null \
  | sort > "$candidate_file"

usable_fast="NO"
usable_raw="NO"
candidate_count="$(wc -l < "$candidate_file" | tr -d ' ')"

check_topics_in_text() {
  local text="$1"
  shift
  local topic
  for topic in "$@"; do
    if ! grep -Fq "$topic" <<< "$text"; then
      return 1
    fi
  done
  return 0
}

while IFS= read -r candidate; do
  [ -n "$candidate" ] || continue
  bag_dir="$candidate"
  if [ "$(basename "$candidate")" != "metadata.yaml" ]; then
    bag_dir="$(dirname "$candidate")"
  fi
  {
    printf '\n## %s\n' "$bag_dir"
    if command -v ros2 >/dev/null 2>&1; then
      timeout 20s ros2 bag info "$bag_dir" 2>&1 || true
    elif [ -f "$bag_dir/metadata.yaml" ]; then
      sed -n '1,220p' "$bag_dir/metadata.yaml"
    else
      printf 'ros2 not found and metadata.yaml unavailable\n'
    fi
  } >> "$info_file"
done < "$candidate_file"

info_text="$(cat "$info_file")"
# shellcheck disable=SC2086
if check_topics_in_text "$info_text" $required_fast; then
  usable_fast="YES"
fi
# shellcheck disable=SC2086
if check_topics_in_text "$info_text" $required_raw; then
  usable_raw="YES"
fi

if [ "$usable_fast" = "YES" ]; then
  usable_rosbag="YES"
else
  usable_rosbag="NO"
fi

cat > "$OUT" <<EOF
# Existing Rosbag Audit

EXISTING_ROSBAG_AUDIT
root=$ROOT
candidate_file_count=$candidate_count
usable_fast_livo_output_bag_available=$usable_fast
usable_raw_sensor_bag_available=$usable_raw
usable_rosbag_available=$usable_rosbag
final_status=$([ "$usable_rosbag" = "YES" ] && printf PASS || printf FAIL)

## Candidates

\`\`\`text
$(cat "$candidate_file")
\`\`\`

## Bag Info

\`\`\`text
$(cat "$info_file")
\`\`\`

## Interpretation

A usable P5 rerun bag must include the minimum FAST-LIVO output topics: /aft_mapped_to_init, /cloud_registered, /Laser_map, /map_status, /tf, and /tf_static. A raw sensor bag is useful for FAST-LIVO debugging but is not directly usable for planner adapter validation.
EOF

printf '%s\n' "$OUT"
