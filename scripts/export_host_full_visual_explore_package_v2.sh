#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LATEST="${ROOT}/test-log/latest"
RUN_DIR="${1:-${GROUND_EXPLORE_RUN_DIR:-${LATEST}}}"
if [ -L "${RUN_DIR}" ]; then
  RUN_DIR="$(readlink -f "${RUN_DIR}")"
fi
if [ -z "${RUN_DIR}" ] || [ "${RUN_DIR}" = "${LATEST}" ] && [ ! -e "${LATEST}" ]; then
  RUN_DIR="${ROOT}/test-log/$(date +%Y%m%d_%H%M%S)_host_full_visual_explore_v2_export_minimal"
fi
mkdir -p "${RUN_DIR}" "${RUN_DIR}/logs" "${RUN_DIR}/summaries" "${ROOT}/test-log/debug_package_manifest"
rm -f "${LATEST}"
ln -s "${RUN_DIR}" "${LATEST}"

RUN_ID="$(basename "${RUN_DIR}")"
PKG="${ROOT}/latest_host_full_visual_explore_package_v2.tar.gz"
STAGE="${ROOT}/test-log/debug_package_manifest/host_full_visual_explore_v2_${RUN_ID}"
FINAL_SUMMARY="${RUN_DIR}/HOST_FULL_PIPELINE_V2_FINAL_SUMMARY.md"
PARTIAL_SUMMARY="${RUN_DIR}/HOST_FULL_PIPELINE_V2_PARTIAL_SUMMARY.md"

if [ ! -s "${FINAL_SUMMARY}" ]; then
  cat >"${FINAL_SUMMARY}" <<EOF
# HOST FULL PIPELINE V2 FINAL SUMMARY

run_dir=${RUN_DIR}
finalized_at=$(date -Is)
finalizer_reason=${GROUND_EXPLORE_FINALIZER_REASON:-EXPORT_MINIMAL}
gazebo_open_likely=UNKNOWN
rviz_open_likely=UNKNOWN
map_topic=UNKNOWN
robot_description_topic=UNKNOWN
joint_states_topic=UNKNOWN
scan_topic=UNKNOWN
odom_topic=UNKNOWN
tf_odom_base_footprint=UNKNOWN
tf_base_footprint_base_link=UNKNOWN
tf_map_base=UNKNOWN
nav2_lifecycle_active=UNKNOWN
navigate_to_pose_action=UNKNOWN
manual_goal_result=UNKNOWN
explore_result=UNKNOWN
current_smallest_blocker=Export ran without an analyzer summary.
recommended_next_fix=UNKNOWN
EOF
fi

if [ ! -s "${PARTIAL_SUMMARY}" ]; then
  cp "${FINAL_SUMMARY}" "${PARTIAL_SUMMARY}" 2>/dev/null || true
fi

rm -rf "${STAGE}"
mkdir -p "${STAGE}/run" "${STAGE}/reports" "${STAGE}/scripts" "${STAGE}/config" "${STAGE}/rviz" "${STAGE}/summaries"

cp -a "${RUN_DIR}/." "${STAGE}/run/" 2>/dev/null || true
cp -a "${ROOT}/reports/." "${STAGE}/reports/" 2>/dev/null || true
cp -a "${ROOT}/scripts/." "${STAGE}/scripts/" 2>/dev/null || true
cp -a "${ROOT}/config/." "${STAGE}/config/" 2>/dev/null || true
cp -a "${ROOT}/rviz/." "${STAGE}/rviz/" 2>/dev/null || true
cp -a "${FINAL_SUMMARY}" "${STAGE}/summaries/HOST_FULL_PIPELINE_V2_FINAL_SUMMARY.md" 2>/dev/null || true
cp -a "${PARTIAL_SUMMARY}" "${STAGE}/summaries/HOST_FULL_PIPELINE_V2_PARTIAL_SUMMARY.md" 2>/dev/null || true
find "${RUN_DIR}" -name '*summary*.md' -type f -exec cp -a {} "${STAGE}/summaries/" \; 2>/dev/null || true

included_files_count="$(find "${STAGE}" -type f 2>/dev/null | wc -l | tr -d ' ')"
package_created_at="$(date -Is)"
current_smallest_blocker="$(grep -h '^current_smallest_blocker=' "${FINAL_SUMMARY}" "${PARTIAL_SUMMARY}" 2>/dev/null | tail -1 | cut -d= -f2-)"
[ -n "${current_smallest_blocker}" ] || current_smallest_blocker="UNKNOWN"

cat >"${STAGE}/package_manifest.md" <<EOF
# Host Full Visual Explore Package V2 Manifest

RUN_ID=${RUN_ID}
RUN_DIR=${RUN_DIR}
tar_gz_path=${PKG}
final_summary=${FINAL_SUMMARY}
partial_summary=${PARTIAL_SUMMARY}
included_files_count=${included_files_count}
package_created_at=${package_created_at}

critical_summaries:
1. ${FINAL_SUMMARY}
2. ${PARTIAL_SUMMARY}
3. ${RUN_DIR}/stop_ground_explore_host_processes_summary.md
4. ${RUN_DIR}/repair_tb3_body_tf_and_spawn_summary.md
5. ${RUN_DIR}/summaries/stage_status.md

current_smallest_blocker=${current_smallest_blocker}
EOF
cp "${STAGE}/package_manifest.md" "${RUN_DIR}/package_manifest.md" 2>/dev/null || true

tar -C "$(dirname "${STAGE}")" -czf "${PKG}" "$(basename "${STAGE}")" || {
  minimal="${ROOT}/test-log/debug_package_manifest/minimal_host_full_visual_explore_v2_${RUN_ID}"
  rm -rf "${minimal}"
  mkdir -p "${minimal}"
  cp "${FINAL_SUMMARY}" "${PARTIAL_SUMMARY}" "${minimal}/" 2>/dev/null || true
  cp "${STAGE}/package_manifest.md" "${minimal}/package_manifest.md" 2>/dev/null || true
  tar -C "$(dirname "${minimal}")" -czf "${PKG}" "$(basename "${minimal}")" || true
}

echo "package=${PKG}"
echo "manifest=${RUN_DIR}/package_manifest.md"
