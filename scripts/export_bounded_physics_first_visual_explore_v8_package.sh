#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LATEST="${ROOT}/test-log/latest"
RUN_DIR="${1:-${GROUND_EXPLORE_RUN_DIR:-${LATEST}}}"
if [ -L "${RUN_DIR}" ]; then RUN_DIR="$(readlink -f "${RUN_DIR}")"; fi
[ -d "${RUN_DIR}" ] || mkdir -p "${RUN_DIR}"
PKG="${ROOT}/latest_bounded_physics_first_visual_explore_v8_package.tar.gz"
STAGE="${ROOT}/test-log/debug_package_manifest/bounded_physics_first_visual_explore_v8_$(basename "${RUN_DIR}")"
FINAL_SUMMARY="${RUN_DIR}/BOUNDED_PHYSICS_FIRST_VISUAL_EXPLORE_V8_FINAL_SUMMARY.md"

mkdir -p "${RUN_DIR}/logs"
git -C "${ROOT}" status --short >"${RUN_DIR}/git_status_v8.txt" 2>&1 || true
git -C "${ROOT}" diff >"${RUN_DIR}/git_diff_v8.patch" 2>&1 || true

rm -rf "${STAGE}"
mkdir -p "${STAGE}/run" "${STAGE}/reports" "${STAGE}/scripts" "${STAGE}/launch" "${STAGE}/config" "${STAGE}/rviz" "${STAGE}/summaries"
cp -a "${RUN_DIR}/." "${STAGE}/run/" 2>/dev/null || true
cp -a "${ROOT}/reports/." "${STAGE}/reports/" 2>/dev/null || true
cp -a "${ROOT}/scripts/." "${STAGE}/scripts/" 2>/dev/null || true
cp -a "${ROOT}/launch/." "${STAGE}/launch/" 2>/dev/null || true
cp -a "${ROOT}/config/." "${STAGE}/config/" 2>/dev/null || true
cp -a "${ROOT}/rviz/." "${STAGE}/rviz/" 2>/dev/null || true
find "${RUN_DIR}" \( -name '*summary*.md' -o -name '*analysis*.md' -o -name 'candidate_results_v8.*' -o -name 'selected_safe_pose_v8.env' \) -type f 2>/dev/null | while read -r f; do
  cp -a "${f}" "${STAGE}/summaries/" 2>/dev/null || true
done

included_files_count="$(find "${STAGE}" -type f 2>/dev/null | wc -l | tr -d ' ')"
failure_class="$(grep -h '^failure_class=' "${FINAL_SUMMARY}" 2>/dev/null | tail -1 | cut -d= -f2-)"
[ -n "${failure_class}" ] || failure_class=UNKNOWN
cat >"${STAGE}/package_manifest.md" <<EOF
# Bounded Physics First Visual Explore V8 Package Manifest

RUN_DIR=${RUN_DIR}
tar_gz_path=${PKG}
final_summary=${FINAL_SUMMARY}
candidate_csv=${RUN_DIR}/candidate_results_v8.csv
candidate_jsonl=${RUN_DIR}/candidate_results_v8.jsonl
selected_safe_pose=${RUN_DIR}/selected_safe_pose_v8.env
included_files_count=${included_files_count}
package_created_at=$(date -Is)
failure_class=${failure_class}
EOF
cp "${STAGE}/package_manifest.md" "${RUN_DIR}/package_manifest.md" 2>/dev/null || true
tar -C "$(dirname "${STAGE}")" -czf "${PKG}" "$(basename "${STAGE}")" || true
echo "package=${PKG}"
echo "manifest=${RUN_DIR}/package_manifest.md"
