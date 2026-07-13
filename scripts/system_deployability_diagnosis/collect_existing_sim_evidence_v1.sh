#!/usr/bin/env bash
set -euo pipefail

GROUND_ROOT="${GROUND_ROOT:-/home/nuaa/ZHY/Ground_Explore_v4}"
MERGE_ROOT="${MERGE_ROOT:-/home/nuaa/ZHY/Ground_Explore_v4_merge_Mapping}"
OUT_ROOT="${OUT_ROOT:-${MERGE_ROOT}/reports/system_deployability_diagnosis}"
OUT_FILE="${OUT_ROOT}/EXISTING_SIM_EVIDENCE_INDEX_V1.md"

mkdir -p "${OUT_ROOT}"

SEARCH_PATHS=()
for p in \
  "${GROUND_ROOT}/reports" \
  "${GROUND_ROOT}/test-log" \
  "${GROUND_ROOT}/STABLE_V8_18_RELEASE_SUMMARY.md" \
  "${GROUND_ROOT}/RUN_STABLE_V8_18.md" \
  "${MERGE_ROOT}/merge_mapping_analysis"; do
  if [[ -e "${p}" ]]; then
    SEARCH_PATHS+=("${p}")
  fi
done

has_pattern() {
  local pattern="$1"
  if [[ "${#SEARCH_PATHS[@]}" -eq 0 ]]; then
    echo "NO"
    return 0
  fi
  if rg -qi --glob '!*.bag' --glob '!*.db3' --glob '!*.mcap' -- "${pattern}" "${SEARCH_PATHS[@]}" >/dev/null 2>&1; then
    echo "YES"
  else
    echo "NO"
  fi
}

v8_14="$(has_pattern 'V8\.14|persistent_interactive_rviz_return_home_v8_14|PERSISTENT_INTERACTIVE_RVIZ_RETURN_HOME')"
v8_18="$(has_pattern 'V8\.18|ctrlc_rviz_shutdown|shutdown_safe')"
gazebo="$(has_pattern 'gazebo_started_once=YES|Gazebo')"
rviz="$(has_pattern 'rviz_started=YES|RViz|rviz_keepalive')"
slam="$(has_pattern 'slam_started=YES|SLAM|map_odom_ready=PASS')"
nav2="$(has_pattern 'nav2_ready=PASS|NavigateToPose|NAV2')"
explore="$(has_pattern 'explore_lite|frontier_or_goal|EXPLORE')"
return_home="$(has_pattern 'return_home_result=PASS|RETURN_HOME|return home')"
p1p4="$(has_pattern 'p1_bridge|p2_runtime|p3_ground_explore_readonly|p4_nav2_shadow|P4_NAV2_SHADOW')"
p5="$(has_pattern 'p5_real_runtime|P5_REAL_RUNTIME|BLOCKED_BY_NO_REAL_DATA_SOURCE')"

yes_count=0
for v in "${v8_14}" "${v8_18}" "${gazebo}" "${rviz}" "${slam}" "${nav2}" "${explore}" "${return_home}" "${p1p4}" "${p5}"; do
  [[ "${v}" == "YES" ]] && yes_count=$((yes_count + 1))
done

if [[ "${yes_count}" -ge 8 ]]; then
  index_result="PASS"
elif [[ "${yes_count}" -ge 4 ]]; then
  index_result="PARTIAL"
else
  index_result="FAIL"
fi

{
  echo "# Existing Simulation Evidence Index V1"
  echo
  echo "EXISTING_SIM_EVIDENCE_INDEX_V1"
  echo "ground_root=${GROUND_ROOT}"
  echo "merge_root=${MERGE_ROOT}"
  echo "generated_output_root=${OUT_ROOT}"
  if [[ -w "${GROUND_ROOT}" ]]; then
    echo "ground_root_writable=YES"
  else
    echo "ground_root_writable=NO"
  fi
  echo "v8_14_evidence_found=${v8_14}"
  echo "v8_18_evidence_found=${v8_18}"
  echo "gazebo_evidence_found=${gazebo}"
  echo "rviz_evidence_found=${rviz}"
  echo "slam_evidence_found=${slam}"
  echo "nav2_evidence_found=${nav2}"
  echo "explore_evidence_found=${explore}"
  echo "return_home_evidence_found=${return_home}"
  echo "merge_mapping_p1_p4_evidence_found=${p1p4}"
  echo "merge_mapping_p5_evidence_found=${p5}"
  echo "evidence_index_result=${index_result}"
  echo
  echo "## Matched Evidence Files"
  for p in "${SEARCH_PATHS[@]}"; do
    echo "- ${p}"
  done
  echo
  echo "## Key Search Terms"
  echo "- V8.14, V8.15, V8.16, V8.17, V8.18"
  echo "- PERSISTENT_INTERACTIVE_RVIZ_RETURN_HOME"
  echo "- NAV2, SLAM, EXPLORE, RETURN_HOME, manual_goal"
  echo "- cmd_vel_nonzero, odom_distance, map_odom, rviz_started, gazebo_started"
  echo "- p1_bridge, p2_runtime, p3_ground_explore_readonly, p4_nav2_shadow, p5_real_runtime"
} > "${OUT_FILE}"

echo "${OUT_FILE}"
