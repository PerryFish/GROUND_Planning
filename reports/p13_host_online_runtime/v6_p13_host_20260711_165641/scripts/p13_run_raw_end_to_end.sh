#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
source "$SCRIPT_DIR/p13_host_env.sh"

REPORT_DIR=${REPORT_DIR:-$(cat "$REPORT_ROOT/LATEST_REPORT_PATH.txt" 2>/dev/null || true)}
if [ -z "${REPORT_DIR:-}" ]; then
  echo "RAW_BLOCKED_NO_DERIVED_REPORT"
  exit 2
fi

SUMMARY_JSON="$REPORT_ROOT/p13_host_runtime_summary.json"
if [ ! -f "$SUMMARY_JSON" ] || ! python3 - "$SUMMARY_JSON" <<'PY'
import json,sys
d=json.load(open(sys.argv[1]))
sys.exit(0 if d.get("planner_success_count",0) >= 10 else 1)
PY
then
  echo "RAW_NOT_RUN_DERIVED_ONLINE_NOT_PASSED"
  exit 2
fi

if [ -z "${FAST_LIVO_LAUNCH_CMD:-}" ]; then
  echo "RAW_BLOCKED_FAST_LIVO_LAUNCH_CMD_NOT_SET"
  echo "Set FAST_LIVO_LAUNCH_CMD to the validated LIO-only FAST-LIVO launch command, then rerun."
  exit 2
fi

echo "RAW_END_TO_END_TEMPLATE_READY"
echo "This script intentionally requires FAST_LIVO_LAUNCH_CMD so it does not guess or alter FAST-LIVO runtime parameters."
echo "Recommended pattern:"
echo "  FAST_LIVO_LAUNCH_CMD='ros2 launch <fast_livo_pkg> <lio_only.launch.py> ...' bash host_runtime/p13/p13_run_raw_end_to_end.sh"
