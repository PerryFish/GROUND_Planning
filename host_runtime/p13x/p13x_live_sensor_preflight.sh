#!/usr/bin/env bash
set -euo pipefail

ROOT=${ROOT:-/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping}
REPORT_ROOT=${REPORT_ROOT:-$ROOT/reports/p13x_live_sensor_preflights}
# shellcheck disable=SC1091
source "$ROOT/host_runtime/p13c/p13c_common.sh"
p13c_safe_source_ros_environment "$ROOT"
REPORT_DIR=$(p13c_allocate_report_dir "$REPORT_ROOT" p13x_live_sensor_preflight)
mkdir -p "$REPORT_DIR"/{evidence,logs,state}
printf '%s\n' "$REPORT_DIR" > "$REPORT_ROOT/LATEST_REPORT_PATH.txt"
{
  printf 'ROS_DOMAIN_ID=%s\n' "${ROS_DOMAIN_ID:-}"
  printf 'RMW_IMPLEMENTATION=%s\n' "${RMW_IMPLEMENTATION:-}"
  printf 'ROS_LOCALHOST_ONLY=%s\n' "${ROS_LOCALHOST_ONLY:-}"
  printf 'synthetic_fallback_used=NO\n'
} > "$REPORT_DIR/evidence/environment.env"
printf 'current_stage=PREFLIGHT\n' > "$REPORT_DIR/state/current_stage.env"
if timeout --signal=INT --kill-after=5s 30s python3 "$ROOT/host_runtime/p13x/p13x_live_preflight.py" \
  --timeout 20 --output-json "$REPORT_DIR/evidence/live_sensor_preflight.json" \
  > "$REPORT_DIR/logs/live_sensor_preflight.log" 2>&1; then
  printf 'result=PASS\n' > "$REPORT_DIR/evidence/preflight_result.env"
  printf 'P13X_LIVE_SENSOR_PREFLIGHT=PASS\nreport=%s\n' "$REPORT_DIR"
else
  rc=$?
  printf 'result=LIVE_SENSOR_CONTRACT_NOT_READY\nreturn_code=%s\n' "$rc" > "$REPORT_DIR/evidence/preflight_result.env"
  printf 'P13X_LIVE_SENSOR_PREFLIGHT=FAIL report=%s\n' "$REPORT_DIR" >&2
  exit "$rc"
fi
