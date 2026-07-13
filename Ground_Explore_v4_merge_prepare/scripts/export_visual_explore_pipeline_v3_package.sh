#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LATEST="${ROOT}/test-log/latest"
RUN_DIR="${1:-${GROUND_EXPLORE_RUN_DIR:-${LATEST}}}"
if [ -L "${RUN_DIR}" ]; then RUN_DIR="$(readlink -f "${RUN_DIR}")"; fi
[ -d "${RUN_DIR}" ] || mkdir -p "${RUN_DIR}"
PKG="${ROOT}/latest_visual_explore_pipeline_v3_package.tar.gz"
STAGE="${ROOT}/test-log/debug_package_manifest/visual_explore_pipeline_v3_$(basename "${RUN_DIR}")"
FINAL_SUMMARY="${RUN_DIR}/VISUAL_EXPLORE_PIPELINE_V3_FINAL_SUMMARY.md"
rm -rf "${STAGE}"
mkdir -p "${STAGE}/run" "${STAGE}/reports" "${STAGE}/scripts" "${STAGE}/config" "${STAGE}/rviz" "${STAGE}/launch" "${STAGE}/summaries"
cp -a "${RUN_DIR}/." "${STAGE}/run/" 2>/dev/null || true
cp -a "${ROOT}/reports/." "${STAGE}/reports/" 2>/dev/null || true
cp -a "${ROOT}/scripts/." "${STAGE}/scripts/" 2>/dev/null || true
cp -a "${ROOT}/config/." "${STAGE}/config/" 2>/dev/null || true
cp -a "${ROOT}/rviz/." "${STAGE}/rviz/" 2>/dev/null || true
cp -a "${ROOT}/launch/." "${STAGE}/launch/" 2>/dev/null || true
find "${RUN_DIR}" -name '*summary*.md' -type f -exec cp -a {} "${STAGE}/summaries/" \; 2>/dev/null || true
current_smallest_blocker="$(grep -h '^current_smallest_blocker=' "${FINAL_SUMMARY}" 2>/dev/null | tail -1 | cut -d= -f2-)"
[ -n "${current_smallest_blocker}" ] || current_smallest_blocker=UNKNOWN
included_files_count="$(find "${STAGE}" -type f 2>/dev/null | wc -l | tr -d ' ')"
cat >"${STAGE}/package_manifest.md" <<EOF
# Visual Explore Pipeline V3 Package Manifest

RUN_DIR=${RUN_DIR}
tar_gz_path=${PKG}
final_summary=${FINAL_SUMMARY}
included_files_count=${included_files_count}
package_created_at=$(date -Is)
current_smallest_blocker=${current_smallest_blocker}
EOF
cp "${STAGE}/package_manifest.md" "${RUN_DIR}/package_manifest.md" 2>/dev/null || true
tar -C "$(dirname "${STAGE}")" -czf "${PKG}" "$(basename "${STAGE}")" || true
echo "package=${PKG}"
echo "manifest=${RUN_DIR}/package_manifest.md"
