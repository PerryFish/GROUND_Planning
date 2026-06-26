#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OWNED_FILE="${SCRIPT_DIR}/runtime/restore_visual/owned_processes.tsv"

if [ ! -f "${OWNED_FILE}" ]; then
  echo "No owned process file found: ${OWNED_FILE}"
  exit 0
fi

printf 'name\tpid\tpgid\trunning\tlog\n'
tail -n +2 "${OWNED_FILE}" | while IFS=$'\t' read -r name pid pgid log started_at; do
  if [ -z "${started_at:-}" ] && [ -n "${pgid:-}" ] && [ -n "${log:-}" ] && [[ "${log}" != /* ]]; then
    started_at="${log}"
    log=""
  fi
  if [ -z "${pgid:-}" ] && [ -z "${log:-}" ] && [ -n "${started_at:-}" ]; then
    log=""
    pgid=""
  fi
  running=NO
  if [ -n "${pid:-}" ] && kill -0 "${pid}" 2>/dev/null; then
    running=YES
  fi
  printf '%s\t%s\t%s\t%s\t%s\n' "${name}" "${pid}" "${pgid}" "${running}" "${log}"
done
