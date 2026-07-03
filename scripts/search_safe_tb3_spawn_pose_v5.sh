#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LATEST="${ROOT}/test-log/latest"
RUN_DIR="${GROUND_EXPLORE_RUN_DIR:-${LATEST}}"
if [ -L "${RUN_DIR}" ]; then RUN_DIR="$(readlink -f "${RUN_DIR}")"; fi
mkdir -p "${RUN_DIR}/logs" "${RUN_DIR}/summaries" "${RUN_DIR}/snapshots" "${RUN_DIR}/ros-log"
rm -f "${LATEST}"
ln -s "${RUN_DIR}" "${LATEST}"
SUMMARY="${RUN_DIR}/safe_spawn_pose_search_v5_summary.md"
LAUNCH="${ROOT}/launch/tb3_simulation_center_spawn_v4.launch.py"

ABORT_REQUESTED=0
declare -a CHILD_PIDS=()

record_child() {
  local pid="$1"
  [ -n "${pid}" ] || return 0
  CHILD_PIDS+=("${pid}")
}

cleanup_children() {
  local pid
  for pid in "${CHILD_PIDS[@]:-}"; do
    kill -TERM "${pid}" >/dev/null 2>&1 || true
  done
  sleep 2
  for pid in "${CHILD_PIDS[@]:-}"; do
    if kill -0 "${pid}" >/dev/null 2>&1; then
      kill -KILL "${pid}" >/dev/null 2>&1 || true
    fi
  done
  GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/emergency_stop_ground_explore_v4.sh" >"${RUN_DIR}/logs/search_pose_emergency_stop.log" 2>&1 || true
}

# shellcheck disable=SC1091
source "${ROOT}/scripts/env_ground_explore_host_final.sh" >"${RUN_DIR}/logs/search_pose_env.log" 2>&1 || true
export HOME="/home/nuaa"
export ROS_LOG_DIR="${RUN_DIR}/ros-log"

topic_exists() { timeout 5 ros2 topic list 2>/dev/null | grep -Fxq "$1"; }
has_log() { rg -qi -- "$1" "${RUN_DIR}/logs" "${RUN_DIR}/ros-log" 2>/dev/null; }
tf_summary_value() { grep -h "^$1=" "${RUN_DIR}/tf_frame_discovery_v5_summary.md" 2>/dev/null | tail -1 | cut -d= -f2-; }
pose_summary_value() { grep -h "^$1=" "${RUN_DIR}/tb3_pose_stability_v5_summary.md" 2>/dev/null | tail -1 | cut -d= -f2-; }
analysis_value() { grep -h "^$1=" "${RUN_DIR}/official_center_spawn_v4_analysis.md" 2>/dev/null | tail -1 | cut -d= -f2-; }

candidate_count=0
best_robot_x=NONE; best_robot_y=NONE; best_robot_z=NONE; best_robot_yaw=NONE
best_selected_robot_base_frame=NONE
best_pose_stable=UNKNOWN
best_scan_topic=FAIL
best_odom_topic=FAIL
best_tf_chain_ready=FAIL
best_map_topic=FAIL
best_costmap_out_of_bounds=NO

write_summary() {
  local result="$1" cause="$2"
  cat >"${SUMMARY}" <<EOF
# Safe Spawn Pose Search V5 Summary

Generated: $(date -Is)
abort_requested=${ABORT_REQUESTED}
pose_search_enabled=${GROUND_EXPLORE_ENABLE_POSE_SEARCH:-0}
max_candidates_effective=${MAX_CANDIDATES:-1}
candidate_count=${candidate_count}
best_robot_x=${best_robot_x}
best_robot_y=${best_robot_y}
best_robot_z=${best_robot_z}
best_robot_yaw=${best_robot_yaw}
best_selected_robot_base_frame=${best_selected_robot_base_frame}
best_pose_stable=${best_pose_stable}
best_scan_topic=${best_scan_topic}
best_odom_topic=${best_odom_topic}
best_tf_chain_ready=${best_tf_chain_ready}
best_map_topic=${best_map_topic}
best_costmap_out_of_bounds=${best_costmap_out_of_bounds}
safe_spawn_pose_search_v5=${result}
root_cause=${cause}
EOF
  cat "${SUMMARY}"
}

trap 'ABORT_REQUESTED=1; cleanup_children; write_summary FAIL "Interrupted before a safe pose was confirmed."; exit 130' INT
trap 'ABORT_REQUESTED=1; cleanup_children; write_summary FAIL "Terminated before a safe pose was confirmed."; exit 143' TERM
trap 'cleanup_children' EXIT

if [ "${GROUND_EXPLORE_ENABLE_POSE_SEARCH:-0}" = "1" ]; then
  poses="${GROUND_EXPLORE_V5_POSES:-0.0,0.0,0.0 0.5,0.0,0.0 0.0,0.5,0.0 0.5,0.5,0.0 1.0,0.5,0.0 0.5,1.0,0.0 1.0,1.0,0.0 -0.5,0.0,0.0 0.0,-0.5,0.0 -0.5,-0.5,0.0}"
  zs="${GROUND_EXPLORE_V5_ZS:-0.01 0.05 0.10}"
  MAX_CANDIDATES="${GROUND_EXPLORE_MAX_CANDIDATES:-10}"
else
  poses="${GROUND_EXPLORE_SINGLE_POSE_X:-0.0},${GROUND_EXPLORE_SINGLE_POSE_Y:-0.0},${GROUND_EXPLORE_SINGLE_POSE_YAW:-0.0}"
  zs="${GROUND_EXPLORE_SINGLE_POSE_Z:-0.05}"
  MAX_CANDIDATES=1
fi

for pose in ${poses}; do
  [ "${ABORT_REQUESTED}" = "1" ] && break
  IFS=',' read -r x y yaw <<<"${pose}"
  for z in ${zs}; do
    [ "${ABORT_REQUESTED}" = "1" ] && break
    if [ "${candidate_count}" -ge "${MAX_CANDIDATES}" ]; then
      break 2
    fi
    candidate_count=$((candidate_count + 1))
    label="$(printf 'candidate_%02d_x%s_y%s_z%s_yaw%s' "${candidate_count}" "${x}" "${y}" "${z}" "${yaw}" | tr '.-' 'pm')"
    echo "${label}" >>"${RUN_DIR}/logs/search_pose_candidates.log"

    GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/emergency_stop_ground_explore_v4.sh" >"${RUN_DIR}/logs/${label}_pre_stop.log" 2>&1 || true
    [ "${ABORT_REQUESTED}" = "1" ] && break
    sleep 2

    ros2 launch "${LAUNCH}" slam:=True headless:=False use_rviz:=False robot_x:="${x}" robot_y:="${y}" robot_z:="${z}" robot_yaw:="${yaw}" >"${RUN_DIR}/logs/${label}_launch.log" 2>&1 &
    pid="$!"
    record_child "${pid}"
    echo "${pid}" >"${RUN_DIR}/${label}.pid"

    waited=0
    while [ "${waited}" -lt 90 ]; do
      [ "${ABORT_REQUESTED}" = "1" ] && break
      sleep 10
      waited=$((waited + 10))
      if topic_exists /scan && topic_exists /odom; then
        break
      fi
    done
    [ "${ABORT_REQUESTED}" = "1" ] && break

    GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" timeout 45 bash "${ROOT}/scripts/snapshot_host_ros_graph_final.sh" >"${RUN_DIR}/logs/${label}_snapshot.log" 2>&1 || true
    cp "${RUN_DIR}/host_ros_graph_snapshot_final.md" "${RUN_DIR}/snapshots/${label}_snapshot.md" 2>/dev/null || true
    GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/analyze_official_center_spawn_v4_result.sh" "${RUN_DIR}" >"${RUN_DIR}/logs/${label}_analyze.log" 2>&1 || true
    GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/check_gazebo_tb3_pose_stability_v5.sh" >"${RUN_DIR}/logs/${label}_pose_stability.log" 2>&1 || true
    GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/discover_tb3_tf_frames_v5.sh" >"${RUN_DIR}/logs/${label}_tf_discovery.log" 2>&1 || true

    spawn_runtime="$(analysis_value spawn_success)"; [ -n "${spawn_runtime}" ] || spawn_runtime=FAIL
    log_spawn_success="$(analysis_value log_spawn_success)"; [ -n "${log_spawn_success}" ] || log_spawn_success=NO
    log_odom_tf_published="$(analysis_value log_odom_tf_published)"; [ -n "${log_odom_tf_published}" ] || log_odom_tf_published=NO
    pose_stable="$(pose_summary_value tb3_pose_stable)"; [ -n "${pose_stable}" ] || pose_stable=UNKNOWN
    scan_topic="$(grep -h '^scan_topic=' "${RUN_DIR}/host_ros_graph_snapshot_final.md" 2>/dev/null | tail -1 | cut -d= -f2-)"; [ -n "${scan_topic}" ] || scan_topic=FAIL
    odom_topic="$(grep -h '^odom_topic=' "${RUN_DIR}/host_ros_graph_snapshot_final.md" 2>/dev/null | tail -1 | cut -d= -f2-)"; [ -n "${odom_topic}" ] || odom_topic=FAIL
    map_topic="$(grep -h '^map_topic=' "${RUN_DIR}/host_ros_graph_snapshot_final.md" 2>/dev/null | tail -1 | cut -d= -f2-)"; [ -n "${map_topic}" ] || map_topic=FAIL
    tf_chain_ready="$(tf_summary_value tf_chain_ready)"; [ -n "${tf_chain_ready}" ] || tf_chain_ready=FAIL
    selected_frame="$(tf_summary_value selected_robot_base_frame)"; [ -n "${selected_frame}" ] || selected_frame=NONE
    costmap_out="$(analysis_value costmap_out_of_bounds)"; [ -n "${costmap_out}" ] || costmap_out=NO

    if [ "${pose_stable}" = "UNKNOWN" ] && [ "${spawn_runtime}" = "PASS" ] && [ "${scan_topic}" = "PASS" ] && [ "${odom_topic}" = "PASS" ] && { [ "${log_odom_tf_published}" = "YES" ] || has_log 'Publishing odom transforms between \[odom\] and \[base_footprint\]'; }; then
      pose_stable=UNKNOWN_NON_BLOCKING
    fi

    {
      echo "candidate=${label}"
      echo "x=${x}"
      echo "y=${y}"
      echo "z=${z}"
      echo "yaw=${yaw}"
      echo "spawn_runtime=${spawn_runtime}"
      echo "log_spawn_success=${log_spawn_success}"
      echo "log_odom_tf_published=${log_odom_tf_published}"
      echo "pose_stable=${pose_stable}"
      echo "scan_topic=${scan_topic}"
      echo "odom_topic=${odom_topic}"
      echo "selected_robot_base_frame=${selected_frame}"
      echo "tf_chain_ready=${tf_chain_ready}"
      echo "map_topic=${map_topic}"
      echo "costmap_out_of_bounds=${costmap_out}"
      echo
    } >>"${RUN_DIR}/safe_spawn_pose_search_v5_candidates.md"

    if [ "${spawn_runtime}" = "PASS" ] && { [ "${pose_stable}" = "PASS" ] || [ "${pose_stable}" = "UNKNOWN_NON_BLOCKING" ]; } && [ "${scan_topic}" = "PASS" ] && [ "${odom_topic}" = "PASS" ] && [ "${selected_frame}" != "NONE" ] && [ "${tf_chain_ready}" = "PASS" ]; then
      best_robot_x="${x}"; best_robot_y="${y}"; best_robot_z="${z}"; best_robot_yaw="${yaw}"
      best_selected_robot_base_frame="${selected_frame}"
      best_pose_stable="${pose_stable}"; best_scan_topic="${scan_topic}"; best_odom_topic="${odom_topic}"
      best_tf_chain_ready="${tf_chain_ready}"; best_map_topic="${map_topic}"; best_costmap_out_of_bounds="${costmap_out}"
      if [ "${map_topic}" = "PASS" ] && [ "${costmap_out}" = "NO" ]; then
        write_summary PASS "Found safe spawn pose without requiring another Gazebo restart."
        exit 0
      fi
      write_summary PARTIAL "Runtime spawn, scan, odom, and TF passed, but map/costmap gate did not fully pass."
      exit 0
    fi

    if [ "${pose_stable}" = "FAIL" ] && [ "${GROUND_EXPLORE_ENABLE_POSE_SEARCH:-0}" = "1" ]; then
      kill -TERM "${pid}" >/dev/null 2>&1 || true
      sleep 2
      kill -KILL "${pid}" >/dev/null 2>&1 || true
      continue
    fi

    break 2
  done
done

if [ "${best_robot_x}" != "NONE" ]; then
  write_summary PARTIAL "Found usable runtime evidence, but not every planning gate passed."
else
  write_summary FAIL "No safe spawn pose was confirmed; default search is single-run to avoid Gazebo restart loops."
fi
