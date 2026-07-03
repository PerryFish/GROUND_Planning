#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LATEST="${ROOT}/test-log/latest"
REPORT="${ROOT}/reports/C2_recover_last_host_pipeline_run.md"
mkdir -p "${ROOT}/reports"

latest_run="$(find "${ROOT}/test-log" -maxdepth 1 -type d -name '*host_full_visual_explore_v2*' -printf '%T@ %p\n' 2>/dev/null | sort -nr | awk 'NR==1 {print $2}')"
if [ -z "${latest_run}" ]; then
  latest_run="$(readlink -f "${LATEST}" 2>/dev/null || true)"
fi
if [ -z "${latest_run}" ] || [ ! -d "${latest_run}" ]; then
  latest_run="NONE"
fi

if [ "${latest_run}" != "NONE" ]; then
  GROUND_EXPLORE_RUN_DIR="${latest_run}" GROUND_EXPLORE_FINALIZER_REASON="MANUAL" bash "${ROOT}/scripts/finalize_host_full_pipeline_v2.sh" >"${latest_run}/logs/recover_last_host_full_pipeline_run.log" 2>&1 || true
  rm -f "${LATEST}"
  ln -s "${latest_run}" "${LATEST}"
fi

FINAL_SUMMARY="${LATEST}/HOST_FULL_PIPELINE_V2_FINAL_SUMMARY.md"
PARTIAL_SUMMARY="${LATEST}/HOST_FULL_PIPELINE_V2_PARTIAL_SUMMARY.md"
PKG="${ROOT}/latest_host_full_visual_explore_package_v2.tar.gz"

cat >"${REPORT}" <<EOF
# C2 Recover Last Host Pipeline Run

Generated: $(date -Is)

latest_run_dir=${latest_run}
final_summary_path=${FINAL_SUMMARY}
partial_summary_path=${PARTIAL_SUMMARY}
package_path=${PKG}
final_summary_created=$([ -s "${FINAL_SUMMARY}" ] && echo PASS || echo FAIL)
partial_summary_created=$([ -s "${PARTIAL_SUMMARY}" ] && echo PASS || echo FAIL)
package_created=$([ -s "${PKG}" ] && echo PASS || echo FAIL)
EOF

echo "latest_run_dir=${latest_run}"
echo "final_summary_path=${FINAL_SUMMARY}"
echo "partial_summary_path=${PARTIAL_SUMMARY}"
echo "package_path=${PKG}"
cat "${REPORT}"
