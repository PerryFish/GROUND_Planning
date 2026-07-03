#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LATEST="${ROOT}/test-log/latest"
RUN_DIR="${GROUND_EXPLORE_RUN_DIR:-${LATEST}}"
if [ -L "${RUN_DIR}" ]; then RUN_DIR="$(readlink -f "${RUN_DIR}")"; fi
mkdir -p "${RUN_DIR}/logs" "${RUN_DIR}/summaries" "${RUN_DIR}/ros-log"

manual="$(grep -h '^manual_goal_test=' "${RUN_DIR}/manual_goal_v8_3_summary.md" 2>/dev/null | tail -1 | cut -d= -f2-)"
if [ "${manual}" != "PASS" ] && [ "${manual}" != "PARTIAL_MOTION_PASS" ]; then
  cat >"${RUN_DIR}/explore_lite_v8_3_summary.md" <<EOF
explore_lite_test=SKIP
failure_class=MANUAL_GOAL_NOT_PASSED
EOF
  cat "${RUN_DIR}/explore_lite_v8_3_summary.md"
  exit 0
fi

GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" NAV2_BASE_FRAME="${NAV2_BASE_FRAME:-base_link}" bash "${ROOT}/scripts/run_explore_lite_nav2_v8_2.sh" >"${RUN_DIR}/logs/run_explore_lite_nav2_v8_3_delegate.log" 2>&1 || true
src="${RUN_DIR}/explore_lite_v8_2_summary.md"
dst="${RUN_DIR}/explore_lite_v8_3_summary.md"
if [ -r "${src}" ]; then
  cp "${src}" "${dst}"
else
  cat >"${dst}" <<EOF
explore_lite_test=FAIL
failure_class=EXPLORE_V8_2_DELEGATE_NO_SUMMARY
EOF
fi
cat "${dst}"
