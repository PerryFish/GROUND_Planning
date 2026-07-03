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

manual_v4="$(grep -h '^manual_goal_v4=' "${RUN_DIR}/manual_goal_v4_summary.md" 2>/dev/null | tail -1 | cut -d= -f2-)"
if [ "${manual_v4:-}" = "PASS" ]; then
  env GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/host_run_explore_lite_v3.sh" >"${RUN_DIR}/logs/explore_lite_v4_delegate.log" 2>&1 || true
else
  cat >"${RUN_DIR}/explore_lite_v3_summary.md" <<EOF
explore_lite_v3=NOT_RUN
frontier_generated=NOT_RUN
explore_goal_sent=NOT_RUN
explore_goal_accepted=NOT_RUN
odom_moved_distance_m=NOT_RUN
root_cause=Manual goal v4 did not pass.
EOF
fi

SRC="${RUN_DIR}/explore_lite_v3_summary.md"
SUMMARY="${RUN_DIR}/explore_lite_v4_summary.md"
getv() { grep -h "^$1=" "${SRC}" 2>/dev/null | tail -1 | cut -d= -f2-; }
explore_lite_v3="$(getv explore_lite_v3)"; [ -n "${explore_lite_v3}" ] || explore_lite_v3=FAIL
cat >"${SUMMARY}" <<EOF
# Explore Lite V4 Summary

Generated: $(date -Is)

explore_lite_pkg_visible=$(getv explore_lite_pkg_visible)
explore_node=$(getv explore_node)
frontier_topic=$(getv frontier_topic)
frontier_generated=$(getv frontier_generated)
frontier_count_observed=$(getv frontier_count_observed)
selected_goal_logged=$(getv selected_goal_logged)
explore_goal_sent=$(getv explore_goal_sent)
explore_goal_accepted=$(getv explore_goal_accepted)
cmd_vel_nonzero_seen=$(getv cmd_vel_nonzero_seen)
cmd_vel_nav_nonzero_seen=$(getv cmd_vel_nav_nonzero_seen)
odom_moved_distance_m=$(getv odom_moved_distance_m)
explore_lite_v4=${explore_lite_v3}
root_cause=$(getv root_cause)
source_summary=${SRC}
EOF
cat "${SUMMARY}"
