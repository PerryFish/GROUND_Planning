#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LATEST="${ROOT}/test-log/latest"
RUN_DIR="${GROUND_EXPLORE_RUN_DIR:-${LATEST}}"
if [ -L "${RUN_DIR}" ]; then RUN_DIR="$(readlink -f "${RUN_DIR}")"; fi
mkdir -p "${RUN_DIR}/logs" "${RUN_DIR}/summaries" "${RUN_DIR}/ros-log"
rm -f "${LATEST}"
ln -s "${RUN_DIR}" "${LATEST}"

env GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/host_run_rviz_only_v3.sh" >"${RUN_DIR}/logs/rviz_only_v4_delegate.log" 2>&1 || true

SRC="${RUN_DIR}/rviz_only_v3_summary.md"
SUMMARY="${RUN_DIR}/rviz_only_v4_summary.md"
rviz_started="$(grep -h '^rviz_started=' "${SRC}" 2>/dev/null | tail -1 | cut -d= -f2-)"
rviz_crash="$(grep -h '^rviz_crash=' "${SRC}" 2>/dev/null | tail -1 | cut -d= -f2-)"
rviz_only_v3="$(grep -h '^rviz_only_v3=' "${SRC}" 2>/dev/null | tail -1 | cut -d= -f2-)"
[ -n "${rviz_started}" ] || rviz_started=FAIL
[ -n "${rviz_crash}" ] || rviz_crash=UNKNOWN
[ -n "${rviz_only_v3}" ] || rviz_only_v3=FAIL
cat >"${SUMMARY}" <<EOF
# RViz Only V4 Summary

Generated: $(date -Is)

rviz_started=${rviz_started}
rviz_crash=${rviz_crash}
rviz_only_v4=${rviz_only_v3}
source_summary=${SRC}
EOF
cat "${SUMMARY}"
