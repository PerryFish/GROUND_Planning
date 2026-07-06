#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
RUN_DIR="${1:-${GROUND_EXPLORE_RUN_DIR:-${ROOT}/test-log/latest}}"
OUT="${ROOT}/latest_host_full_visual_explore_package.tar.gz"
TMP_OUT="/tmp/latest_host_full_visual_explore_package.$$.$(date +%Y%m%d_%H%M%S).tar.gz"

if [ ! -e "${RUN_DIR}" ]; then
  echo "ERROR: RUN_DIR does not exist: ${RUN_DIR}" >&2
  exit 0
fi

mkdir -p "${RUN_DIR}/reports" "${RUN_DIR}/commands"
{
  echo "# Host Full Visual Explore Package Manifest"
  echo
  echo "Generated: $(date -Is)"
  echo "workspace=${ROOT}"
  echo "run_dir=${RUN_DIR}"
  echo
  echo "## Included"
  echo "- current run directory"
  echo "- reports"
  echo "- scripts"
  echo "- config"
  echo "- rviz"
} >"${RUN_DIR}/package_manifest.md"

tar -czf "${TMP_OUT}" -C "${ROOT}" \
  "$(realpath --relative-to="${ROOT}" "${RUN_DIR}")" \
  reports \
  scripts \
  config \
  rviz \
  test-log/latest 2>/tmp/ground_host_full_tar.err || {
    cat /tmp/ground_host_full_tar.err >&2 || true
    exit 0
  }

if [ -s "${TMP_OUT}" ]; then
  mv "${TMP_OUT}" "${OUT}"
fi

echo "${OUT}"
