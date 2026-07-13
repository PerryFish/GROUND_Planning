#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
source "$SCRIPT_DIR/p13_host_env.sh"

REPORT_DIR=${REPORT_DIR:-$(cat "$REPORT_ROOT/LATEST_REPORT_PATH.txt" 2>/dev/null || true)}
if [ -z "${REPORT_DIR:-}" ] || [ ! -d "$REPORT_DIR" ]; then
  echo "P13_COLLECT_BLOCKED_NO_REPORT_DIR"
  exit 2
fi

SUMMARY_TXT="$REPORT_ROOT/p13_host_runtime_summary.txt"
SUMMARY_JSON="$REPORT_ROOT/p13_host_runtime_summary.json"
PACKAGE="$REPORT_ROOT/p13_host_runtime_latest.tar.gz"

python3 "$SCRIPT_DIR/tools/p13_summarize_runtime.py" --report-dir "$REPORT_DIR" --summary-txt "$SUMMARY_TXT" --summary-json "$SUMMARY_JSON"

cd "$REPORT_ROOT"
tar --exclude='*.db3' --exclude='build' --exclude='install' --exclude='log' -czf "$PACKAGE" "$(basename "$REPORT_DIR")" p13_host_runtime_summary.txt p13_host_runtime_summary.json
sha256sum "$PACKAGE" > "$PACKAGE.sha256"
echo "P13_COLLECT_DONE"
echo "summary=$SUMMARY_TXT"
echo "package=$PACKAGE"
cat "$PACKAGE.sha256"
