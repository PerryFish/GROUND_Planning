#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OWNED_FILE="${SCRIPT_DIR}/runtime/restore_visual/owned_processes.tsv"

if [ ! -f "${OWNED_FILE}" ]; then
  echo "No owned process file found: ${OWNED_FILE}"
  exit 0
fi

tail -n +2 "${OWNED_FILE}" | while IFS=$'\t' read -r name pid pgid log started_at; do
  [ -n "${pid:-}" ] || continue
  if kill -0 "${pid}" 2>/dev/null; then
    echo "Stopping ${name} pid=${pid} pgid=${pgid} log=${log}"
    if [ -n "${pgid:-}" ] && [ "${pgid}" != "0" ]; then
      kill -INT "-${pgid}" 2>/dev/null || true
    else
      kill -INT "${pid}" 2>/dev/null || true
    fi
  fi
done

sleep 2

tail -n +2 "${OWNED_FILE}" | while IFS=$'\t' read -r name pid pgid log started_at; do
  [ -n "${pid:-}" ] || continue
  if kill -0 "${pid}" 2>/dev/null; then
    echo "Terminating ${name} pid=${pid} pgid=${pgid}"
    if [ -n "${pgid:-}" ] && [ "${pgid}" != "0" ]; then
      kill -TERM "-${pgid}" 2>/dev/null || true
    else
      kill -TERM "${pid}" 2>/dev/null || true
    fi
  fi
done

sleep 2

tail -n +2 "${OWNED_FILE}" | while IFS=$'\t' read -r name pid pgid log started_at; do
  [ -n "${pid:-}" ] || continue
  if kill -0 "${pid}" 2>/dev/null; then
    echo "Killing ${name} pid=${pid} pgid=${pgid}"
    if [ -n "${pgid:-}" ] && [ "${pgid}" != "0" ]; then
      kill -KILL "-${pgid}" 2>/dev/null || true
    else
      kill -KILL "${pid}" 2>/dev/null || true
    fi
  fi
done
