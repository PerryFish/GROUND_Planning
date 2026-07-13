#!/usr/bin/env bash
set -euo pipefail

GROUND_ROOT="${GROUND_ROOT:-/home/nuaa/ZHY/Ground_Explore_v4}"
MERGE_ROOT="${MERGE_ROOT:-/home/nuaa/ZHY/Ground_Explore_v4_merge_Mapping}"
OUT_ROOT="${OUT_ROOT:-${MERGE_ROOT}/reports/system_deployability_diagnosis}"
SCRIPT_ROOT="${SCRIPT_ROOT:-${MERGE_ROOT}/scripts/system_deployability_diagnosis}"
TARGET_PACKAGE="${GROUND_ROOT}/latest_system_deployability_diagnosis_v1_package.tar.gz"
FALLBACK_PACKAGE="${MERGE_ROOT}/latest_system_deployability_diagnosis_v1_package.tar.gz"

mkdir -p "${OUT_ROOT}"
STAGE="$(mktemp -d /tmp/system_deployability_diagnosis_v1.XXXXXX)"
trap 'rm -rf "${STAGE}"' EXIT

mkdir -p "${STAGE}/Ground_Explore_v4/reports" "${STAGE}/Ground_Explore_v4/scripts" "${STAGE}/Ground_Explore_v4_merge_Mapping/merge_mapping_analysis"

if [[ -d "${OUT_ROOT}" ]]; then
  cp -a "${OUT_ROOT}" "${STAGE}/Ground_Explore_v4/reports/system_deployability_diagnosis"
fi
if [[ -d "${SCRIPT_ROOT}" ]]; then
  cp -a "${SCRIPT_ROOT}" "${STAGE}/Ground_Explore_v4/scripts/system_deployability_diagnosis"
fi
if [[ -d "${GROUND_ROOT}/reports/real_robot" ]]; then
  cp -a "${GROUND_ROOT}/reports/real_robot" "${STAGE}/Ground_Explore_v4/reports/real_robot"
fi
if [[ -d "${GROUND_ROOT}/reports/jetson_nano_deployment" ]]; then
  cp -a "${GROUND_ROOT}/reports/jetson_nano_deployment" "${STAGE}/Ground_Explore_v4/reports/jetson_nano_deployment"
fi

for f in STABLE_V8_18_RELEASE_SUMMARY.md README_STABLE_V8_18.md RUN_STABLE_V8_18.md; do
  if [[ -f "${GROUND_ROOT}/${f}" ]]; then
    cp -a "${GROUND_ROOT}/${f}" "${STAGE}/Ground_Explore_v4/${f}"
  fi
done

if [[ -d "${MERGE_ROOT}/merge_mapping_analysis/p5_real_runtime" ]]; then
  mkdir -p "${STAGE}/Ground_Explore_v4_merge_Mapping/merge_mapping_analysis/p5_real_runtime"
  if command -v rsync >/dev/null 2>&1; then
    rsync -a \
      --exclude='*.bag' --exclude='*.db3' --exclude='*.mcap' --exclude='*.tar.gz' \
      --exclude='build' --exclude='install' --exclude='log' --exclude='test-log' \
      "${MERGE_ROOT}/merge_mapping_analysis/p5_real_runtime/" \
      "${STAGE}/Ground_Explore_v4_merge_Mapping/merge_mapping_analysis/p5_real_runtime/"
  else
    tar \
      --exclude='*.bag' --exclude='*.db3' --exclude='*.mcap' --exclude='*.tar.gz' \
      --exclude='build' --exclude='install' --exclude='log' --exclude='test-log' \
      -C "${MERGE_ROOT}/merge_mapping_analysis/p5_real_runtime" -cf - . \
      | tar -C "${STAGE}/Ground_Explore_v4_merge_Mapping/merge_mapping_analysis/p5_real_runtime" -xf -
  fi
fi

find "${STAGE}" \( -name '*.bag' -o -name '*.db3' -o -name '*.mcap' -o -name '*.tar.gz' \) -delete
find "${STAGE}" \( -type d -name build -o -type d -name install -o -type d -name log -o -type d -name test-log -o -type d -name __pycache__ \) -prune -exec rm -rf {} +

PACKAGE_PATH="${FALLBACK_PACKAGE}"
if [[ -w "${GROUND_ROOT}" ]]; then
  PACKAGE_PATH="${TARGET_PACKAGE}"
fi

tar -czf "${PACKAGE_PATH}" -C "${STAGE}" .

PACKAGE_REPORT="${OUT_ROOT}/PACKAGE_EXPORT_STATUS_V1.md"
{
  echo "# Package Export Status V1"
  echo
  echo "PACKAGE_EXPORT_STATUS_V1"
  echo "target_package=${TARGET_PACKAGE}"
  echo "fallback_package=${FALLBACK_PACKAGE}"
  if [[ "${PACKAGE_PATH}" == "${TARGET_PACKAGE}" ]]; then
    echo "target_package_created=YES"
    echo "fallback_package_created=NO"
  else
    echo "target_package_created=NO"
    echo "fallback_package_created=YES"
    echo "target_package_blocker=GROUND_ROOT_NOT_WRITABLE_IN_CURRENT_SANDBOX"
  fi
  echo "package=${PACKAGE_PATH}"
  echo "final_status=PASS"
} > "${PACKAGE_REPORT}"

echo "${PACKAGE_PATH}"
