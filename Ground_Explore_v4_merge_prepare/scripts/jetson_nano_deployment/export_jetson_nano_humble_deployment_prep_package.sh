#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
PKG="${ROOT}/latest_jetson_nano_humble_deployment_prep_package.tar.gz"
cd "${ROOT}" || exit 2

include=(
  reports/jetson_nano_deployment
  config/jetson_nano_deployment
  scripts/jetson_nano_deployment
)

[ -e README_STABLE_V8_18.md ] && include+=(README_STABLE_V8_18.md)
[ -e RUN_STABLE_V8_18.md ] && include+=(RUN_STABLE_V8_18.md)
[ -e STABLE_V8_18_RELEASE_SUMMARY.md ] && include+=(STABLE_V8_18_RELEASE_SUMMARY.md)
[ -d reports/real_robot ] && include+=(reports/real_robot)

rm -f "${PKG}"

if tar \
  --exclude='build' \
  --exclude='build/*' \
  --exclude='*/build' \
  --exclude='*/build/*' \
  --exclude='install' \
  --exclude='install/*' \
  --exclude='*/install' \
  --exclude='*/install/*' \
  --exclude='log' \
  --exclude='log/*' \
  --exclude='*/log' \
  --exclude='*/log/*' \
  --exclude='test-log' \
  --exclude='test-log/*' \
  --exclude='*/test-log' \
  --exclude='*/test-log/*' \
  --exclude='*.tar.gz' \
  --exclude='*.bag' \
  --exclude='*.db3' \
  --exclude='*.mcap' \
  -czf "${PKG}" "${include[@]}"; then
  echo "package_created=YES"
  echo "package_path=${PKG}"
  exit 0
else
  echo "package_created=NO"
  echo "package_path=${PKG}"
  exit 1
fi

