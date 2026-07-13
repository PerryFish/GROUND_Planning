#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
GIT_DIR_ABS="${GIT_DIR_ABS:-${ROOT}/.git_ground_explore_v4_stable_v8_18}"
REPORT="${ROOT}/reports/STABLE_V8_18_LARGE_FILE_GUARD.md"
MAX_BYTES=$((50 * 1024 * 1024))
GIT=(git --git-dir="${GIT_DIR_ABS}" --work-tree="${ROOT}")

mkdir -p "${ROOT}/reports"
cd "${ROOT}" || exit 2

staged="$(mktemp)"
bad="$(mktemp)"
trap 'rm -f "${staged}" "${bad}"' EXIT

if ! "${GIT[@]}" rev-parse --git-dir >/dev/null 2>&1; then
  echo "large_file_guard=FAIL"
  echo "reason=custom_git_dir_not_initialized"
  exit 2
fi

"${GIT[@]}" diff --cached --name-only --diff-filter=ACMRT >"${staged}" 2>/dev/null || true

while IFS= read -r f; do
  [ -n "${f}" ] || continue
  [ -f "${ROOT}/${f}" ] || continue
  size="$(stat -c '%s' "${ROOT}/${f}" 2>/dev/null || echo 0)"
  reason=""
  case "${f}" in
    build/*|*/build/*|install/*|*/install/*|log/*|*/log/*|test-log/*|*/test-log/*)
      reason="forbidden_runtime_directory"
      ;;
    *.tar.gz|*.zip|*.7z|*.bag|*.db3|*.mcap|*.core|core|core.*|*/core|*/core.*)
      reason="forbidden_archive_bag_or_core"
      ;;
    */__pycache__/*|__pycache__/*|*.pyc|*.pyo|.cache/*|*/.cache/*|.colcon/*|*/.colcon/*|.vscode/*|*/.vscode/*|.idea/*|*/.idea/*|*.tmp|*.bak|*.swp|*~)
      reason="forbidden_cache_or_editor_file"
      ;;
  esac
  if [ "${size}" -gt "${MAX_BYTES}" ]; then
    reason="${reason:+${reason},}over_50MB"
  fi
  if [ -n "${reason}" ]; then
    printf '%s\t%s\t%s\n' "${f}" "${size}" "${reason}" >>"${bad}"
  fi
done <"${staged}"

staged_count="$(wc -l <"${staged}" | tr -d ' ')"
bad_count="$(wc -l <"${bad}" | tr -d ' ')"
status=PASS
[ "${bad_count}" -gt 0 ] && status=FAIL

cat >"${REPORT}" <<EOF
# Stable V8.18 Large File Guard

generated_at=$(date -Is)

GROUND_EXPLORE_V4_STABLE_V8_18_LARGE_FILE_GUARD
root=${ROOT}
custom_git_dir=${GIT_DIR_ABS}
staged_file_count=${staged_count}
blocked_file_count=${bad_count}
max_file_size_bytes=${MAX_BYTES}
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
