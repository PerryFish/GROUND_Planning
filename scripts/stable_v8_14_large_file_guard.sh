#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
REPORT="${ROOT}/reports/STABLE_V8_14_LARGE_FILE_GUARD.md"
mkdir -p "${ROOT}/reports"
cd "${ROOT}" || exit 2

tmp="$(mktemp)"
bad="$(mktemp)"
trap 'rm -f "${tmp}" "${bad}"' EXIT

git ls-files -co --exclude-standard -- . >"${tmp}" 2>/dev/null || find . -type f | sed 's#^\./##' >"${tmp}"

while IFS= read -r f; do
  [ -n "${f}" ] || continue
  [ -f "${ROOT}/${f}" ] || continue
  size="$(stat -c '%s' "${ROOT}/${f}" 2>/dev/null || echo 0)"
  reason=""
  case "${f}" in
    build/*|install/*|log/*|test-log/*) reason="forbidden_runtime_directory" ;;
    *.tar.gz|*.zip|*.7z|*.bag|*.db3|*.mcap|*.core|core|core.*) reason="forbidden_binary_or_archive" ;;
    */__pycache__/*|*.pyc|.cache/*|.colcon/*|.vscode/*|.idea/*) reason="forbidden_cache_or_editor_file" ;;
  esac
  if [ "${size}" -gt $((50 * 1024 * 1024)) ]; then
    reason="${reason:+${reason},}over_50MB"
  fi
  if [ -n "${reason}" ]; then
    printf '%s\t%s\t%s\n' "${f}" "${size}" "${reason}" >>"${bad}"
  fi
done <"${tmp}"

bad_count="$(wc -l <"${bad}" | tr -d ' ')"
status=PASS
[ "${bad_count}" -gt 0 ] && status=FAIL

cat >"${REPORT}" <<EOF
# Stable V8.14 Large File Guard

generated_at=$(date -Is)

GROUND_EXPLORE_V4_STABLE_V8_14_LARGE_FILE_GUARD
root=${ROOT}
candidate_file_count=$(wc -l <"${tmp}" | tr -d ' ')
blocked_file_count=${bad_count}
large_file_guard=${status}

## Blocked Files

EOF
if [ "${bad_count}" -gt 0 ]; then
  awk -F '\t' '{printf "- path=%s size=%s reason=%s\n", $1, $2, $3}' "${bad}" >>"${REPORT}"
else
  echo "NONE" >>"${REPORT}"
fi

cat "${REPORT}"
[ "${status}" = "PASS" ]
