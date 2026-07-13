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

env GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/host_run_manual_goal_v3.sh" >"${RUN_DIR}/logs/manual_goal_v4_delegate.log" 2>&1 || true

SRC="${RUN_DIR}/manual_goal_v3_summary.md"
SUMMARY="${RUN_DIR}/manual_goal_v4_summary.md"
getv() { grep -h "^$1=" "${SRC}" 2>/dev/null | tail -1 | cut -d= -f2-; }
manual_goal_v3="$(getv manual_goal_v3)"; [ -n "${manual_goal_v3}" ] || manual_goal_v3=FAIL
cat >"${SUMMARY}" <<EOF
# Manual Goal V4 Summary

Generated: $(date -Is)

precheck_ready=$(getv precheck_ready)
manual_goal_pose=$(getv manual_goal_pose)
manual_goal_accepted=$(getv manual_goal_accepted)
nav2_plan_seen=$(getv nav2_plan_seen)
cmd_vel_nonzero_seen=$(getv cmd_vel_nonzero_seen)
cmd_vel_nav_nonzero_seen=$(getv cmd_vel_nav_nonzero_seen)
odom_moved_distance_m=$(getv odom_moved_distance_m)
nav2_result=$(getv nav2_result)
manual_goal_v4=${manual_goal_v3}
root_cause=$(getv root_cause)
source_summary=${SRC}
EOF
cat "${SUMMARY}"
