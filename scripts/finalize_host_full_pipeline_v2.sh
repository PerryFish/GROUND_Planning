#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LATEST="${ROOT}/test-log/latest"
RUN_DIR="${GROUND_EXPLORE_RUN_DIR:-${1:-${LATEST}}}"
if [ -L "${RUN_DIR}" ]; then
  RUN_DIR="$(readlink -f "${RUN_DIR}")"
fi
if [ -z "${RUN_DIR}" ] || [ "${RUN_DIR}" = "${LATEST}" ] && [ ! -e "${LATEST}" ]; then
  RUN_DIR="${ROOT}/test-log/$(date +%Y%m%d_%H%M%S)_host_full_visual_explore_v2_finalized"
fi

mkdir -p "${RUN_DIR}/logs" "${RUN_DIR}/summaries" "${RUN_DIR}/reports" "${ROOT}/test-log" "${ROOT}/reports"
rm -f "${LATEST}"
ln -s "${RUN_DIR}" "${LATEST}"

FINAL_SUMMARY="${RUN_DIR}/HOST_FULL_PIPELINE_V2_FINAL_SUMMARY.md"
PARTIAL_SUMMARY="${RUN_DIR}/HOST_FULL_PIPELINE_V2_PARTIAL_SUMMARY.md"
REASON="${GROUND_EXPLORE_FINALIZER_REASON:-${2:-MANUAL}}"
FINALIZER_LOG="${RUN_DIR}/logs/finalize_host_full_pipeline_v2.log"
PKG="${ROOT}/latest_host_full_visual_explore_package_v2.tar.gz"

value_from_file() {
  local file="$1"
  local key="$2"
  grep -h "^${key}=" "${file}" 2>/dev/null | tail -1 | cut -d= -f2-
}
first_value() {
  local key="$1"
  shift
  local file value
  for file in "$@"; do
    value="$(value_from_file "${file}" "${key}")"
    if [ -n "${value}" ]; then
      echo "${value}"
      return 0
    fi
  done
  echo "UNKNOWN"
}
last_snapshot() {
  ls -1t "${RUN_DIR}"/snapshots/snapshot_*.md "${RUN_DIR}"/host_ros_graph_snapshot_final.md 2>/dev/null | head -1
}
yn_from_pass() {
  local value="$1"
  if [ "${value}" = "PASS" ]; then
    echo YES
  elif [ "${value}" = "FAIL" ]; then
    echo NO
  else
    echo UNKNOWN
  fi
}

SNAP="$(last_snapshot)"
OFFICIAL="${RUN_DIR}/summaries/official_candidate_summary.md"
REPAIR="${RUN_DIR}/repair_tb3_body_tf_and_spawn_summary.md"
SPLIT="${RUN_DIR}/summaries/split_fallback_summary.md"
MANUAL="${RUN_DIR}/summaries/manual_goal_summary.md"
EXPLORE="${RUN_DIR}/summaries/explore_lite_summary.md"
STOP="${RUN_DIR}/stop_ground_explore_host_processes_summary.md"

latest_available_logs="$(find "${RUN_DIR}" -maxdepth 3 -type f \( -name '*.log' -o -name '*summary*.md' -o -name 'stage_status.md' \) 2>/dev/null | sed "s#^${RUN_DIR}/##" | sort | head -80 | tr '\n' ';')"
[ -n "${latest_available_logs}" ] || latest_available_logs="NONE"

export GROUND_EXPLORE_RUN_DIR="${RUN_DIR}"
if [ -x "${ROOT}/scripts/analyze_host_full_pipeline_result_v2.sh" ]; then
  bash "${ROOT}/scripts/analyze_host_full_pipeline_result_v2.sh" "${RUN_DIR}" >"${FINALIZER_LOG}.analyze" 2>&1 || true
fi

map_topic="$(first_value map_topic "${FINAL_SUMMARY}" "${SNAP}" "${REPAIR}" "${OFFICIAL}" "${SPLIT}")"
robot_description_topic="$(first_value robot_description_topic "${FINAL_SUMMARY}" "${SNAP}" "${REPAIR}" "${OFFICIAL}" "${SPLIT}")"
joint_states_topic="$(first_value joint_states_topic "${FINAL_SUMMARY}" "${SNAP}" "${REPAIR}" "${OFFICIAL}" "${SPLIT}")"
scan_topic="$(first_value scan_topic "${FINAL_SUMMARY}" "${SNAP}" "${REPAIR}" "${OFFICIAL}" "${SPLIT}")"
odom_topic="$(first_value odom_topic "${FINAL_SUMMARY}" "${SNAP}" "${REPAIR}" "${OFFICIAL}" "${SPLIT}")"
tf_odom_base_footprint="$(first_value tf_odom_base_footprint "${FINAL_SUMMARY}" "${SNAP}" "${REPAIR}" "${OFFICIAL}" "${SPLIT}")"
tf_base_footprint_base_link="$(first_value tf_base_footprint_base_link "${FINAL_SUMMARY}" "${SNAP}" "${REPAIR}" "${OFFICIAL}" "${SPLIT}")"
tf_map_base="$(first_value tf_map_base "${FINAL_SUMMARY}" "${SNAP}" "${REPAIR}" "${OFFICIAL}" "${SPLIT}")"
nav2_lifecycle_active="$(first_value nav2_lifecycle_active "${FINAL_SUMMARY}" "${SNAP}" "${SPLIT}")"
navigate_to_pose_action="$(first_value navigate_to_pose_action "${FINAL_SUMMARY}" "${SNAP}" "${SPLIT}")"
manual_goal_result="$(first_value manual_goal_result "${FINAL_SUMMARY}" "${MANUAL}")"
[ "${manual_goal_result}" != "UNKNOWN" ] || manual_goal_result="$(first_value host_manual_goal_final "${MANUAL}")"
[ "${manual_goal_result}" != "UNKNOWN" ] || manual_goal_result=NOT_RUN
explore_result="$(first_value explore_result "${FINAL_SUMMARY}" "${EXPLORE}")"
[ "${explore_result}" != "UNKNOWN" ] || explore_result="$(first_value host_explore_lite_final "${EXPLORE}")"
[ "${explore_result}" != "UNKNOWN" ] || explore_result=NOT_RUN

rviz_open_likely="$(first_value rviz_open_likely "${FINAL_SUMMARY}")"
[ "${rviz_open_likely}" != "UNKNOWN" ] || rviz_open_likely="$(yn_from_pass "$(first_value rviz_alive "${SNAP}" "${OFFICIAL}")")"
gazebo_open_likely="$(first_value gazebo_open_likely "${FINAL_SUMMARY}")"
if [ "${gazebo_open_likely}" = "UNKNOWN" ]; then
  gzclient_alive="$(first_value gzclient_alive "${SNAP}" "${OFFICIAL}")"
  gzserver_alive="$(first_value gzserver_alive "${SNAP}" "${OFFICIAL}")"
  if [ "${gzclient_alive}" = "PASS" ] || [ "${gzserver_alive}" = "PASS" ]; then
    gazebo_open_likely=YES
  elif [ "${gzclient_alive}" = "FAIL" ] && [ "${gzserver_alive}" = "FAIL" ]; then
    gazebo_open_likely=NO
  fi
fi

current_smallest_blocker="$(first_value current_smallest_blocker "${FINAL_SUMMARY}")"
recommended_next_fix="$(first_value recommended_next_fix "${FINAL_SUMMARY}")"
if [ "${current_smallest_blocker}" = "UNKNOWN" ]; then
  current_smallest_blocker="Interrupted or incomplete run; use available stage logs and rerun if needed."
fi
if [ "${recommended_next_fix}" = "UNKNOWN" ]; then
  if [ "${map_topic}" = "PASS" ] && { [ "${tf_odom_base_footprint}" != "PASS" ] || [ "${tf_base_footprint_base_link}" != "PASS" ]; }; then
    recommended_next_fix=FIX_ODOM_TF
  elif [ "${scan_topic}" != "PASS" ] || [ "${odom_topic}" != "PASS" ]; then
    recommended_next_fix=FIX_SPAWN
  else
    recommended_next_fix=UNKNOWN
  fi
fi

interrupted=NO
[ "${REASON}" = "INTERRUPTED" ] && interrupted=YES

cat >"${PARTIAL_SUMMARY}" <<EOF
# HOST FULL PIPELINE V2 PARTIAL SUMMARY

run_dir=${RUN_DIR}
finalized_at=$(date -Is)
finalizer_reason=${REASON}
interrupted=${interrupted}
latest_available_logs=${latest_available_logs}
gazebo_open_likely=${gazebo_open_likely}
rviz_open_likely=${rviz_open_likely}
map_topic=${map_topic}
robot_description_topic=${robot_description_topic}
joint_states_topic=${joint_states_topic}
scan_topic=${scan_topic}
odom_topic=${odom_topic}
tf_odom_base_footprint=${tf_odom_base_footprint}
tf_base_footprint_base_link=${tf_base_footprint_base_link}
tf_map_base=${tf_map_base}
nav2_lifecycle_active=${nav2_lifecycle_active}
navigate_to_pose_action=${navigate_to_pose_action}
manual_goal_result=${manual_goal_result}
explore_result=${explore_result}
current_smallest_blocker=${current_smallest_blocker}
recommended_next_fix=${recommended_next_fix}
package_path=${PKG}
EOF

if [ ! -s "${FINAL_SUMMARY}" ]; then
  cp "${PARTIAL_SUMMARY}" "${FINAL_SUMMARY}"
else
  if ! grep -q '^finalizer_reason=' "${FINAL_SUMMARY}"; then
    {
      echo
      echo "finalized_at=$(date -Is)"
      echo "finalizer_reason=${REASON}"
      echo "interrupted=${interrupted}"
      echo "partial_summary=${PARTIAL_SUMMARY}"
      echo "package_path=${PKG}"
    } >>"${FINAL_SUMMARY}"
  fi
fi

cp "${FINAL_SUMMARY}" "${LATEST}/HOST_FULL_PIPELINE_V2_FINAL_SUMMARY.md" 2>/dev/null || true
cp "${PARTIAL_SUMMARY}" "${LATEST}/HOST_FULL_PIPELINE_V2_PARTIAL_SUMMARY.md" 2>/dev/null || true

if [ -x "${ROOT}/scripts/export_host_full_visual_explore_package_v2.sh" ]; then
  bash "${ROOT}/scripts/export_host_full_visual_explore_package_v2.sh" "${RUN_DIR}" >"${FINALIZER_LOG}.export" 2>&1 || true
fi

if [ ! -s "${PKG}" ]; then
  STAGE="${ROOT}/test-log/debug_package_manifest/minimal_host_full_visual_explore_v2_$(basename "${RUN_DIR}")"
  rm -rf "${STAGE}"
  mkdir -p "${STAGE}/run" "${STAGE}/reports"
  cp "${FINAL_SUMMARY}" "${PARTIAL_SUMMARY}" "${STAGE}/run/" 2>/dev/null || true
  cp -a "${ROOT}/reports/." "${STAGE}/reports/" 2>/dev/null || true
  cat >"${STAGE}/package_manifest.md" <<EOF
RUN_DIR=${RUN_DIR}
tar_gz_path=${PKG}
final_summary=${FINAL_SUMMARY}
partial_summary=${PARTIAL_SUMMARY}
included_files_count=$(find "${STAGE}" -type f 2>/dev/null | wc -l)
package_created_at=$(date -Is)
EOF
  tar -C "$(dirname "${STAGE}")" -czf "${PKG}" "$(basename "${STAGE}")" >/dev/null 2>&1 || true
fi

cat >"${FINALIZER_LOG}" <<EOF
run_dir=${RUN_DIR}
final_summary=${FINAL_SUMMARY}
partial_summary=${PARTIAL_SUMMARY}
package=${PKG}
finalizer_reason=${REASON}
EOF

cat "${FINAL_SUMMARY}" 2>/dev/null || cat "${PARTIAL_SUMMARY}"
