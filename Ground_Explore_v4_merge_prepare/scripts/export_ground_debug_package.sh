#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
OUT="${ROOT}/latest_ground_explore_debug_package.tar.gz"
TMP_OUT="/tmp/latest_ground_explore_debug_package.$$.$(date +%Y%m%d_%H%M%S).tar.gz"
MANIFEST_ROOT="${ROOT}/test-log/debug_package_manifest"
STAGE="${MANIFEST_ROOT}/$(date +%Y%m%d_%H%M%S)"

mkdir -p "${ROOT}/test-log/latest" "${MANIFEST_ROOT}" "${STAGE}"
mkdir -p "${STAGE}/m_explore_git"

if [ -d "${ROOT}/ros2_ws/src/m-explore-ros2" ]; then
  find "${ROOT}/ros2_ws/src/m-explore-ros2" -maxdepth 5 -type f \
    | grep -E "package.xml|CMakeLists.txt|launch/|config/" \
    | sed "s#${ROOT}/##" >"${STAGE}/m_explore_file_manifest.txt" || true
fi

if [ -d "${ROOT}/ros2_ws/src/m-explore-ros2/.git" ]; then
  cp "${ROOT}/ros2_ws/src/m-explore-ros2/.git/HEAD" "${STAGE}/m_explore_git/HEAD" 2>/dev/null || true
  cp "${ROOT}/ros2_ws/src/m-explore-ros2/.git/config" "${STAGE}/m_explore_git/config" 2>/dev/null || true
  (cd "${ROOT}/ros2_ws/src/m-explore-ros2" && git rev-parse HEAD >"${STAGE}/m_explore_git/commit.txt" 2>/dev/null) || true
else
  {
    echo "m-explore-ros2 .git directory missing in Ground_Explore_v4"
    echo "source_status=copied_from_local_workspace_or_export_without_git_metadata"
  } >"${STAGE}/m_explore_git/MISSING.txt"
fi

if tar -czf "${TMP_OUT}" -C "${ROOT}" \
  scripts \
  reports \
  config \
  launch \
  rviz \
  test-log/latest \
  test-log/debug_package_manifest; then
  if [ -s "${TMP_OUT}" ]; then
    mv "${TMP_OUT}" "${OUT}"
  else
    echo "ERROR: debug package temp archive is empty: ${TMP_OUT}" >&2
  fi
else
  echo "ERROR: tar failed while creating debug package: ${TMP_OUT}" >&2
fi

echo "${OUT}"
