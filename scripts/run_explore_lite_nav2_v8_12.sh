#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
RUN_DIR="${GROUND_EXPLORE_RUN_DIR:-${ROOT}/test-log/latest}"
BASE_FRAME="${NAV2_BASE_FRAME:-base_link}"
if [ -L "${RUN_DIR}" ]; then RUN_DIR="$(readlink -f "${RUN_DIR}")"; fi
mkdir -p "${RUN_DIR}/logs"
python3 "${ROOT}/scripts/generate_explore_lite_runtime_v8_10.py" \
  --run-dir "${RUN_DIR}" \
  --nav2-base-frame "${BASE_FRAME}" \
  --profile auto \
  --output "${RUN_DIR}/explore_lite_v8_12_runtime.yaml" \
  --report "${RUN_DIR}/explore_lite_runtime_v8_12.md"
python3 "${ROOT}/scripts/monitor_explore_execution_v8_12.py" \
  --run-dir "${RUN_DIR}" \
  --base-frame "${BASE_FRAME}" \
  --params-file "${RUN_DIR}/explore_lite_v8_12_runtime.yaml" \
  --timeout-sec "${V8_12_EXPLORE_TIMEOUT_SEC:-360}" \
  --target-distance-m "${V8_12_EXPLORE_TARGET_DISTANCE_M:-3.0}" \
  --output-json "${RUN_DIR}/explore_execution_watchdog_v8_12.json" \
  --output-md "${RUN_DIR}/explore_execution_watchdog_v8_12.md" \
  --output-csv "${RUN_DIR}/explore_execution_events_v8_12.csv"
