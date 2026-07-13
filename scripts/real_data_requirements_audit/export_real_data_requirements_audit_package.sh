#!/usr/bin/env bash
set -u

ROOT="/home/nuaa/ZHY/Ground_Explore_v4_merge_Mapping"
OUT="$ROOT/latest_real_data_requirements_audit_package.tar.gz"
MANIFEST="$ROOT/merge_mapping_analysis/real_data_requirements_audit/package_manifest.txt"
mkdir -p "$(dirname "$MANIFEST")"

{
  printf '%s\n' "merge_mapping_analysis/real_data_requirements_audit"
  printf '%s\n' "scripts/real_data_requirements_audit"
  printf '%s\n' "config/real_data_requirements_audit"
  [ -d "$ROOT/merge_mapping_analysis/p5_real_runtime" ] && printf '%s\n' "merge_mapping_analysis/p5_real_runtime"
  [ -d "$ROOT/merge_mapping_analysis/p4_nav2_shadow" ] && printf '%s\n' "merge_mapping_analysis/p4_nav2_shadow"
  for f in \
    merge_mapping_analysis/p1_bridge/P1_VALIDATION_REPORT.md \
    merge_mapping_analysis/p1_bridge/P1_INTERFACE_CONTRACT_REALIZED.md \
    merge_mapping_analysis/p2_runtime/P2_RUNTIME_VALIDATION_REPORT.md \
    merge_mapping_analysis/p2_runtime/P2_TOPIC_CONTRACT_CHECK.md \
    merge_mapping_analysis/p2_runtime/P2_TF_CLOSURE_CHECK.md \
    merge_mapping_analysis/p3_ground_explore_readonly/P3_GROUND_EXPLORE_READONLY_REPORT.md \
    merge_mapping_analysis/p3_ground_explore_readonly/P3_EXPLORE_LITE_INTERFACE_MATCH.md \
    merge_mapping_analysis/p4_nav2_shadow/P4_NAV2_SHADOW_PLANNING_REPORT.md; do
    [ -f "$ROOT/$f" ] && printf '%s\n' "$f"
  done
} | sort -u > "$MANIFEST"

tar --exclude='build' \
  --exclude='install' \
  --exclude='log' \
  --exclude='__pycache__' \
  --exclude='*.bag' \
  --exclude='*.db3' \
  --exclude='*.mcap' \
  --exclude='*.tar.gz' \
  -czf "$OUT" \
  -C "$ROOT" \
  -T "$MANIFEST"

printf '%s\n' "$OUT"
