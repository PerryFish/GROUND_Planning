#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LATEST="${ROOT}/test-log/latest"
RUN_DIR="${1:-${GROUND_EXPLORE_RUN_DIR:-${LATEST}}}"
if [ -L "${RUN_DIR}" ]; then RUN_DIR="$(readlink -f "${RUN_DIR}")"; fi
[ -d "${RUN_DIR}" ] || mkdir -p "${RUN_DIR}"
PKG="${ROOT}/latest_stable_lock_rviz_nav2_explore_v8_1_package.tar.gz"
STAGE="${ROOT}/test-log/debug_package_manifest/stable_lock_rviz_nav2_explore_v8_1_$(basename "${RUN_DIR}")"
FINAL_SUMMARY="${RUN_DIR}/STABLE_LOCK_RVIZ_NAV2_EXPLORE_V8_1_FINAL_SUMMARY.md"

mkdir -p "${RUN_DIR}/logs"
git -C "${ROOT}" status --short >"${RUN_DIR}/git_status_v8_1.txt" 2>&1 || true
git -C "${ROOT}" diff >"${RUN_DIR}/git_diff_v8_1.patch" 2>&1 || true

if [ ! -s "${FINAL_SUMMARY}" ]; then
  candidate_count="$(awk 'END{print (NR>0?NR-1:0)}' "${RUN_DIR}/candidate_results_v8_1.csv" 2>/dev/null || echo 0)"
  candidate_pass_count="$(grep -c ',PASS,' "${RUN_DIR}/candidate_results_v8_1.csv" 2>/dev/null || echo 0)"
  best_candidate_index="$(grep -m1 ',PASS,' "${RUN_DIR}/candidate_results_v8_1.csv" 2>/dev/null | cut -d, -f1)"
  [ -n "${best_candidate_index}" ] || best_candidate_index=NONE
  cat >"${FINAL_SUMMARY}" <<EOF
# Stable Lock RViz Nav2 Explore V8.1 Final Summary

generated_at=$(date -Is)
run_dir=${RUN_DIR}
interrupted=YES
candidate_count=${candidate_count}
candidate_pass_count=${candidate_pass_count}
selected_candidate_index=${best_candidate_index}
final_status=FAIL
failure_class=FINAL_SUMMARY_RECOVERED_BY_EXPORT

GROUND_EXPLORE_V4_V8_1_STABLE_LOCK_RVIZ_NAV2_EXPLORE_SUMMARY
root=${ROOT}
log_dir=${RUN_DIR}
debug_package=${PKG}
candidate_count=${candidate_count}
candidate_pass_count=${candidate_pass_count}
selected_candidate_index=${best_candidate_index}
interrupted=YES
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
find "${RUN_DIR}" \( -name '*summary*.md' -o -name '*v8_1*.json' -o -name '*v8_1*.jsonl' -o -name '*v8_1*.csv' -o -name 'selected_stable_pose_v8_1.env' \) -type f 2>/dev/null | while read -r f; do
  cp -a "${f}" "${STAGE}/summaries/" 2>/dev/null || true
done

included_files_count="$(find "${STAGE}" -type f 2>/dev/null | wc -l | tr -d ' ')"
failure_class="$(grep -h '^failure_class=' "${FINAL_SUMMARY}" 2>/dev/null | tail -1 | cut -d= -f2-)"
[ -n "${failure_class}" ] || failure_class=UNKNOWN
cat >"${STAGE}/package_manifest.md" <<EOF
# Stable Lock RViz Nav2 Explore V8.1 Package Manifest

RUN_DIR=${RUN_DIR}
tar_gz_path=${PKG}
final_summary=${FINAL_SUMMARY}
candidate_csv=${RUN_DIR}/candidate_results_v8_1.csv
candidate_jsonl=${RUN_DIR}/candidate_results_v8_1.jsonl
selected_stable_pose=${RUN_DIR}/selected_stable_pose_v8_1.env
selected_stable_pose_json=${RUN_DIR}/selected_stable_pose_v8_1.json
stable_lock_hold=${RUN_DIR}/stable_lock_hold_v8_1.json
included_files_count=${included_files_count}
package_created_at=$(date -Is)
failure_class=${failure_class}
EOF
cp "${STAGE}/package_manifest.md" "${RUN_DIR}/package_manifest.md" 2>/dev/null || true
tar -C "$(dirname "${STAGE}")" -czf "${PKG}" "$(basename "${STAGE}")" || true
echo "package=${PKG}"
echo "manifest=${RUN_DIR}/package_manifest.md"
