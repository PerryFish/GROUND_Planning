#!/usr/bin/env bash
set -u

ROOT="/home/nuaa/ZHY/Ground_Explore_v4_merge_Mapping"
OUT_DIR="$ROOT/merge_mapping_analysis/real_data_requirements_audit"
OUT="$OUT_DIR/FAST_LIVO_OUTPUT_BAG_VALIDATION.md"
mkdir -p "$OUT_DIR"

BAG="${FAST_LIVO_BAG:-}"
required=(/aft_mapped_to_init /cloud_registered /Laser_map /map_status /tf /tf_static)
bag_info=""
usable="NO"
missing=""

if [ -z "$BAG" ]; then
  bag_info="FAST_LIVO_BAG environment variable is not set."
elif [ ! -e "$BAG" ]; then
  bag_info="FAST_LIVO_BAG does not exist: $BAG"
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
  usable="YES"
fi

cat > "$OUT" <<EOF
# FAST-LIVO Output Bag Validation

FAST_LIVO_OUTPUT_BAG_VALIDATION
fast_livo_bag=${BAG:-UNSET}
required_topics=/aft_mapped_to_init,/cloud_registered,/Laser_map,/map_status,/tf,/tf_static
missing_topics=${missing:-NONE}
usable_for_p5_rerun=$usable
final_status=$([ "$usable" = "YES" ] && printf PASS || printf FAIL)

## ros2 bag info

\`\`\`text
$bag_info
\`\`\`
EOF

printf '%s\n' "$OUT"
