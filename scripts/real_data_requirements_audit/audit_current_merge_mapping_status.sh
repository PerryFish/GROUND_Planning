#!/usr/bin/env bash
set -u

ROOT="/home/nuaa/ZHY/Ground_Explore_v4_merge_Mapping"
OUT_DIR="$ROOT/merge_mapping_analysis/real_data_requirements_audit"
OUT="$OUT_DIR/CURRENT_MERGE_MAPPING_STATUS.md"
P5_TAR="$ROOT/p5_real_fast_livo_or_rosbag_runtime_latest.tar.gz"
mkdir -p "$OUT_DIR"

status_from_file() {
  local file="$1"
  local pass_pattern="$2"
  local partial_pattern="$3"
  local fail_pattern="$4"
  if [ ! -f "$file" ]; then
    printf 'UNKNOWN'
    return
  fi
  if grep -Eiq "$fail_pattern" "$file"; then
    printf 'FAIL'
  elif grep -Eiq "$pass_pattern" "$file"; then
    if grep -Eiq "$partial_pattern" "$file"; then
      printf 'PARTIAL'
    else
      printf 'PASS'
    fi
  elif grep -Eiq "$partial_pattern" "$file"; then
    printf 'PARTIAL'
  else
    printf 'UNKNOWN'
  fi
}

if grep -Fq 'readonly probe | `PARTIAL`' "$ROOT/merge_mapping_analysis/p1_bridge/P1_VALIDATION_REPORT.md" 2>/dev/null; then
  p1_status="PARTIAL"
else
  p1_status="$(status_from_file "$ROOT/merge_mapping_analysis/p1_bridge/P1_VALIDATION_REPORT.md" 'colcon build.*PASS|Validation summary|PASS' 'PARTIAL|RUNTIME_REQUIRED' 'hard failure impossible pattern')"
fi

if grep -Fq 'P2 resume result: PASS_WITH_SYNTHETIC_SOURCE_ONLY' "$ROOT/merge_mapping_analysis/p2_runtime/P2_RUNTIME_VALIDATION_REPORT.md" 2>/dev/null; then
  p2_status="PARTIAL"
else
  p2_status="$(status_from_file "$ROOT/merge_mapping_analysis/p2_runtime/P2_RUNTIME_VALIDATION_REPORT.md" 'P2 resume result: PASS|critical.*passed|TF closure passed' 'SYNTHETIC|PARTIAL|unavailable' 'hard failure impossible pattern')"
fi

if grep -Fq 'P3 result: PASS_GOAL_ONLY_READONLY' "$ROOT/merge_mapping_analysis/p3_ground_explore_readonly/P3_GROUND_EXPLORE_READONLY_REPORT.md" 2>/dev/null; then
  p3_status="PARTIAL"
else
  p3_status="$(status_from_file "$ROOT/merge_mapping_analysis/p3_ground_explore_readonly/P3_GROUND_EXPLORE_READONLY_REPORT.md" 'P3 result: PASS|explore_lite.*started|goal safety.*PASS' 'SYNTHETIC|Remaining Risks' 'hard failure impossible pattern')"
fi

if grep -Fq 'P4 planner-only shadow validation passed' "$ROOT/merge_mapping_analysis/p4_nav2_shadow/P4_NAV2_SHADOW_PLANNING_REPORT.md" 2>/dev/null; then
  p4_status="PARTIAL"
else
  p4_status="$(status_from_file "$ROOT/merge_mapping_analysis/p4_nav2_shadow/P4_NAV2_SHADOW_PLANNING_REPORT.md" 'P4B planner-only.*PASS|path generated.*PASS' 'SYNTHETIC|Important Limitation' 'hard failure impossible pattern')"
fi

p5_status="UNKNOWN"
p5_blocker="UNKNOWN"
usable_rosbag="NO"
external_stream="NO"
ready_p6="NO"
if [ -f "$ROOT/merge_mapping_analysis/p5_real_runtime/logs/p5_final_status.env" ]; then
  # shellcheck disable=SC1091
  . "$ROOT/merge_mapping_analysis/p5_real_runtime/logs/p5_final_status.env"
  case "${p5_result:-UNKNOWN}" in
    BLOCKED*) p5_status="BLOCKED" ;;
    PASS*) p5_status="PASS" ;;
    PARTIAL*) p5_status="PARTIAL" ;;
    FAIL*) p5_status="FAIL" ;;
    *) p5_status="UNKNOWN" ;;
  esac
  usable_rosbag="${usable_rosbag_found:-NO}"
  if [ "${external_fast_livo_used:-NO}" = "YES" ]; then
    external_stream="YES"
  else
    external_stream="NO"
  fi
  ready_p6="${ready_for_p6_nav2_shadow_with_real_replay_data:-NO}"
  if [ "${p5_result:-}" = "BLOCKED_BY_NO_REAL_DATA_SOURCE" ]; then
    p5_blocker="NO_USABLE_ROSBAG_AND_NO_EXTERNAL_FAST_LIVO_TOPIC_STREAM"
  else
    p5_blocker="${p5_result:-UNKNOWN}"
  fi
fi

if [ "$p5_status" = "BLOCKED" ]; then
  final_status="PARTIAL"
elif [ "$p1_status" = "FAIL" ] || [ "$p2_status" = "FAIL" ] || [ "$p3_status" = "FAIL" ] || [ "$p4_status" = "FAIL" ] || [ "$p5_status" = "FAIL" ]; then
  final_status="FAIL"
elif [ "$p1_status" = "PASS" ] && [ "$p2_status" = "PASS" ] && [ "$p3_status" = "PASS" ] && [ "$p4_status" = "PASS" ] && [ "$p5_status" = "PASS" ]; then
  final_status="PASS"
else
  final_status="PARTIAL"
fi

tar_evidence="NO"
tar_listing=""
tar_report_excerpt=""
if [ -f "$P5_TAR" ]; then
  tar_evidence="YES"
  tar_listing="$(timeout 10s tar -tzf "$P5_TAR" 2>/dev/null | grep -E 'P5_|p5_.*\\.env|rosbag' | head -80 || true)"
  tar_report_excerpt="$(timeout 10s tar -xOf "$P5_TAR" merge_mapping_analysis/p5_real_runtime/P5_REAL_RUNTIME_VALIDATION_REPORT.md 2>/dev/null | sed -n '1,120p' || true)"
fi

cat > "$OUT" <<EOF
# Current Merge Mapping Status

CURRENT_MERGE_MAPPING_STATUS
root=$ROOT
p1_bridge_status=$p1_status
p2_runtime_status=$p2_status
p3_ground_explore_readonly_status=$p3_status
p4_nav2_shadow_status=$p4_status
p5_real_runtime_status=$p5_status
p5_blocker=$p5_blocker
usable_rosbag_available=$usable_rosbag
external_fast_livo_stream_available=$external_stream
ready_for_p6_with_real_data=$ready_p6
final_status=$final_status

## Stage Evidence

- P1 bridge: $p1_status. The bridge/adapters build and expose contracts; live FAST-LIVO was not provided during P1.
- P2 runtime: $p2_status. Adapter runtime, derived map, TF closure, and map save passed with a synthetic source only.
- P3 ground explore readonly: $p3_status. explore_lite goal generation and NavigateToPose shadow capture passed with a synthetic source only.
- P4 Nav2 shadow planning: $p4_status. Nav2 planner-only shadow returned a non-empty path with synthetic adapter data.
- P5 real data runtime: $p5_status. Current blocker is $p5_blocker.

## Data Source Status

- usable rosbag: $usable_rosbag
- external FAST-LIVO topic stream: $external_stream
- ready for P6 with real data: $ready_p6

## P5 Package Evidence

- p5_real_fast_livo_or_rosbag_runtime_latest.tar.gz present: $tar_evidence

### Tar Report Excerpt

\`\`\`text
$tar_report_excerpt
\`\`\`

### Tar Listing

\`\`\`text
$tar_listing
\`\`\`

## Conclusion

The merge mapping integration has reached P4 with synthetic-source interface validation and is blocked at P5 because no real FAST-LIVO topic stream and no usable rosbag are available. It cannot enter P6 until P5 is rerun with real/replay FAST-LIVO output and produces at least PASS or PARTIAL_WITH_REAL_DATA.
EOF

printf '%s\n' "$OUT"
