#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LATEST="${ROOT}/test-log/latest"
RUN_DIR="${1:-${GROUND_EXPLORE_RUN_DIR:-${LATEST}}}"
if [ -L "${RUN_DIR}" ]; then RUN_DIR="$(readlink -f "${RUN_DIR}")"; fi
[ -d "${RUN_DIR}" ] || mkdir -p "${RUN_DIR}"
PKG="${ROOT}/latest_no_silent_exit_visual_nav2_explore_v8_3_package.tar.gz"
FINAL_SUMMARY="${RUN_DIR}/NO_SILENT_EXIT_VISUAL_NAV2_EXPLORE_V8_3_FINAL_SUMMARY.md"
STAGE="${ROOT}/test-log/debug_package_manifest/no_silent_exit_visual_nav2_explore_v8_3_$(basename "${RUN_DIR}")"

mkdir -p "${RUN_DIR}/logs"
git -C "${ROOT}" status --short >"${RUN_DIR}/git_status_v8_3.txt" 2>&1 || true
git -C "${ROOT}" diff >"${RUN_DIR}/git_diff_v8_3.patch" 2>&1 || true

if [ ! -s "${FINAL_SUMMARY}" ]; then
  cat >"${FINAL_SUMMARY}" <<EOF
# No Silent Exit Visual Nav2 Explore V8.3 Final Summary

generated_at=$(date -Is)
run_dir=${RUN_DIR}
interrupted=YES
final_status=FAIL
failure_class=FINAL_SUMMARY_RECOVERED_BY_EXPORT

GROUND_EXPLORE_V4_V8_3_NO_SILENT_EXIT_VISUAL_NAV2_EXPLORE_SUMMARY
root=${ROOT}
log_dir=${RUN_DIR}
debug_package=${PKG}
run_started=YES
first_console_output_seen=YES
silent_exit_prevented=YES
final_status=FAIL
failure_class=FINAL_SUMMARY_RECOVERED_BY_EXPORT
user_next_file=${FINAL_SUMMARY}
fallback_upload=${PKG}
EOF
fi

rm -rf "${STAGE}"
mkdir -p "${STAGE}/run" "${STAGE}/reports" "${STAGE}/scripts" "${STAGE}/launch" "${STAGE}/config" "${STAGE}/rviz" "${STAGE}/summaries"
cp -a "${RUN_DIR}/." "${STAGE}/run/" 2>/dev/null || true
cp -a "${ROOT}/reports/." "${STAGE}/reports/" 2>/dev/null || true
cp -a "${ROOT}/scripts/." "${STAGE}/scripts/" 2>/dev/null || true
cp -a "${ROOT}/launch/." "${STAGE}/launch/" 2>/dev/null || true
cp -a "${ROOT}/config/." "${STAGE}/config/" 2>/dev/null || true
cp -a "${ROOT}/rviz/." "${STAGE}/rviz/" 2>/dev/null || true
find "${RUN_DIR}" \( -name '*summary*.md' -o -name '*v8_3*.json' -o -name '*v8_3*.csv' -o -name '*v8_3*.jsonl' -o -name '*v8_1*.json' -o -name '*v8_1*.csv' -o -name 'selected_stable_pose_v8_3.env' -o -name 'console_v8_3.log' -o -name 'STAGE_TIMELINE_V8_3.md' \) -type f 2>/dev/null | while read -r f; do
  cp -a "${f}" "${STAGE}/summaries/" 2>/dev/null || true
done
included_files_count="$(find "${STAGE}" -type f 2>/dev/null | wc -l | tr -d ' ')"
failure_class="$(grep -h '^failure_class=' "${FINAL_SUMMARY}" 2>/dev/null | tail -1 | cut -d= -f2-)"
[ -n "${failure_class}" ] || failure_class=UNKNOWN
cat >"${STAGE}/package_manifest.md" <<EOF
# No Silent Exit Visual Nav2 Explore V8.3 Package Manifest

RUN_DIR=${RUN_DIR}
tar_gz_path=${PKG}
final_summary=${FINAL_SUMMARY}
console=${RUN_DIR}/console_v8_3.log
stage_timeline=${RUN_DIR}/STAGE_TIMELINE_V8_3.md
included_files_count=${included_files_count}
package_created_at=$(date -Is)
failure_class=${failure_class}
EOF
cp "${STAGE}/package_manifest.md" "${RUN_DIR}/package_manifest.md" 2>/dev/null || true
tar -C "$(dirname "${STAGE}")" -czf "${PKG}" "$(basename "${STAGE}")" || true
echo "package=${PKG}"
echo "manifest=${RUN_DIR}/package_manifest.md"
