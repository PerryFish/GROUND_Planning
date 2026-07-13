#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
RUN_ID="$(date +%Y%m%d_%H%M%S)_host_full_visual_explore"
RUN_DIR="${ROOT}/test-log/${RUN_ID}"
LATEST="${ROOT}/test-log/latest"
RVIZ_CFG="${ROOT}/rviz/ground_explore_v4_visual.rviz"
REPORT="${ROOT}/reports/HOST_FULL_VISUAL_EXPLORE_PIPELINE_REPORT.md"
FINAL_SUMMARY="${RUN_DIR}/HOST_FULL_PIPELINE_FINAL_SUMMARY.md"

mkdir -p "${RUN_DIR}/logs" "${RUN_DIR}/summaries" "${RUN_DIR}/snapshots" "${RUN_DIR}/rviz" "${RUN_DIR}/reports" "${RUN_DIR}/commands" "${ROOT}/reports"
rm -f "${LATEST}"
ln -s "${RUN_DIR}" "${LATEST}"

# shellcheck disable=SC1091
source "${ROOT}/scripts/env_ground_explore_host_final.sh" >"${RUN_DIR}/logs/env_ground_explore_host_final.log" 2>&1 || true
export ROS_LOG_DIR="${RUN_DIR}/logs/ros"
mkdir -p "${ROS_LOG_DIR}"

echo "cd ${ROOT} && bash scripts/host_run_full_visual_explore_pipeline.sh" >"${RUN_DIR}/commands/one_command.txt"

node_exists() { timeout 5 ros2 node list 2>/dev/null | grep -Fxq "$1"; }
topic_exists() { timeout 5 ros2 topic list 2>/dev/null | grep -Fxq "$1"; }
action_exists() { timeout 5 ros2 action list 2>/dev/null | grep -Fxq "$1"; }
lifecycle_active() { timeout 5 ros2 lifecycle get "$1" 2>/dev/null | grep -qi "active"; }

snapshot() {
  local stage="$1"
  GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/snapshot_host_ros_graph_final.sh" >"${RUN_DIR}/logs/snapshot_${stage}.stdout.log" 2>&1 || true
  cp "${LATEST}/host_ros_graph_snapshot_final.md" "${RUN_DIR}/snapshots/snapshot_${stage}.md" 2>/dev/null || true
}
snap_value() {
  local stage="$1"
  local key="$2"
  grep -h "^${key}=" "${RUN_DIR}/snapshots/snapshot_${stage}.md" 2>/dev/null | tail -1 | cut -d= -f2-
}
summary_value() {
  local file="$1"
  local key="$2"
  grep -h "^${key}=" "${file}" 2>/dev/null | tail -1 | cut -d= -f2-
}
official_ready_from_stage() {
  local stage="$1"
  [ "$(snap_value "${stage}" gzserver_alive)" = "PASS" ] &&
  [ "$(snap_value "${stage}" robot_description_topic)" = "PASS" ] &&
  [ "$(snap_value "${stage}" joint_states_topic)" = "PASS" ] &&
  [ "$(snap_value "${stage}" scan_topic)" = "PASS" ] &&
  [ "$(snap_value "${stage}" odom_topic)" = "PASS" ] &&
  [ "$(snap_value "${stage}" tf_odom_base_footprint)" = "PASS" ] &&
  [ "$(snap_value "${stage}" tf_base_footprint_base_link)" = "PASS" ] &&
  [ "$(snap_value "${stage}" map_topic)" = "PASS" ] &&
  { [ "$(snap_value "${stage}" tf_map_odom)" = "PASS" ] || [ "$(snap_value "${stage}" tf_map_base)" = "PASS" ]; } &&
  [ "$(snap_value "${stage}" nav2_lifecycle_active)" = "PASS" ] &&
  [ "$(snap_value "${stage}" navigate_to_pose_action)" = "PASS" ]
}
map_error_root_from_stage() {
  local stage="$1"
  if [ "$(snap_value "${stage}" scan_topic)" = "FAIL" ]; then
    echo "TB3_NOT_SPAWNED_OR_LASER_MISSING"
  elif [ "$(snap_value "${stage}" odom_topic)" = "FAIL" ]; then
    echo "DIFF_DRIVE_ODOM_MISSING"
  elif [ "$(snap_value "${stage}" tf_odom_base_footprint)" = "FAIL" ]; then
    echo "ODOM_BASE_TF_MISSING"
  elif [ "$(snap_value "${stage}" map_topic)" = "FAIL" ]; then
    echo "SLAM_MAP_NOT_PUBLISHED"
  elif [ "$(snap_value "${stage}" tf_map_odom)" = "FAIL" ] && [ "$(snap_value "${stage}" map_topic)" = "PASS" ]; then
    echo "MAP_ODOM_TF_MISSING"
  elif [ "$(snap_value "${stage}" nav2_lifecycle_active)" = "FAIL" ]; then
    echo "NAV2_NOT_ACTIVE"
  elif [ "$(snap_value "${stage}" navigate_to_pose_action)" = "FAIL" ]; then
    echo "NAV2_ACTION_MISSING"
  else
    echo "UNKNOWN"
  fi
}
ensure_rviz() {
  if ! pgrep -x rviz2 >/dev/null 2>&1 && [ -r "${RVIZ_CFG}" ]; then
    rviz2 -d "${RVIZ_CFG}" >"${RUN_DIR}/logs/rviz_after_core_ready.log" 2>&1 &
    echo "$!" >"${RUN_DIR}/rviz/rviz_after_core_ready.pid"
  fi
}
write_report() {
  local current_blocker="$1"
  cat >"${REPORT}" <<EOF
# HOST Full Visual Explore Pipeline Report

Generated: $(date -Is)

## Why One-Command Pipeline

The previous host run opened Gazebo and RViz, but RViz reported `Frame [map] does not exist` and `No map received`. That means windows alone are not enough; the script must verify spawn, scan, odom, TF, map, Nav2, manual goal, and explore_lite automatically.

## RViz Error Meaning

- `Frame [map] does not exist`: no valid map frame is currently available in TF.
- `No map received`: `/map` was not published or RViz could not receive it.

The pipeline maps this to the smallest upstream blocker using snapshots:

- missing `/scan`: TurtleBot3 spawn or laser missing
- missing `/odom`: diff drive odom missing
- missing `odom -> base_footprint`: odom/base TF missing
- missing `/map`: SLAM map not published
- `/map` exists but no `map -> odom`: map/odom TF missing
- Nav2 inactive or no action: Nav2 startup issue

## Results

official_candidate_core_ready=${official_candidate_core_ready}
split_core_ready=${split_core_ready}
final_core_ready=${final_core_ready}
manual_goal_result=${manual_result}
explore_lite_result=${explore_result}
rviz_map_error=${rviz_map_error}
rviz_no_map_received=${rviz_no_map_received}
rviz_map_error_root=${rviz_map_error_root}

official_candidate_summary=${RUN_DIR}/summaries/official_candidate_summary.md
split_fallback_summary=${RUN_DIR}/summaries/split_fallback_summary.md
manual_goal_summary=${RUN_DIR}/summaries/manual_goal_summary.md
explore_lite_summary=${RUN_DIR}/summaries/explore_lite_summary.md
final_summary=${RUN_DIR}/HOST_FULL_PIPELINE_FINAL_SUMMARY.md

current_smallest_blocker=${current_blocker}

## Official Candidate

official_candidate_core_ready=${official_candidate_core_ready}

## Split Fallback

split_core_ready=${split_core_ready}

## Final Core

final_core_ready=${final_core_ready}

## Manual Goal

manual_goal_result=${manual_result}

## explore_lite

explore_lite_result=${explore_result}

## Three Files To Check

1. /home/nuaa/ZHY/Ground_Explore_v4/test-log/latest/HOST_FULL_PIPELINE_FINAL_SUMMARY.md
2. /home/nuaa/ZHY/Ground_Explore_v4/reports/HOST_FULL_VISUAL_EXPLORE_PIPELINE_REPORT.md
3. /home/nuaa/ZHY/Ground_Explore_v4/latest_host_full_visual_explore_package.tar.gz
EOF
  cp "${REPORT}" "${RUN_DIR}/reports/HOST_FULL_VISUAL_EXPLORE_PIPELINE_REPORT.md" 2>/dev/null || true
}

cat >"${RUN_DIR}/package_manifest.md" <<EOF
# Host Full Visual Explore Run

Generated: $(date -Is)
run_id=${RUN_ID}
run_dir=${RUN_DIR}
EOF

pkill -f "tb3_simulation_launch.py" || true
pkill -f "spawn_entity.py" || true
pkill -f "gzserver" || true
pkill -f "gzclient" || true
pkill -f "rviz2" || true
sleep 2

official_candidate_core_ready=FAIL
rviz_map_error=NO
rviz_no_map_received=NO
rviz_map_error_root=UNKNOWN

ros2 launch nav2_bringup tb3_simulation_launch.py slam:=True headless:=False use_rviz:=True \
  >"${RUN_DIR}/logs/official_candidate_launch.log" 2>&1 &
echo "$!" >"${RUN_DIR}/official_candidate_launch.pid"

last_official_stage="official_00"
for i in $(seq 1 15); do
  sleep 10
  stage="$(printf 'official_%02d' "${i}")"
  snapshot "${stage}"
  last_official_stage="${stage}"
  if official_ready_from_stage "${stage}"; then
    official_candidate_core_ready=PASS
    break
  fi
done

grep -Rqi "Frame \\[map\\] does not exist" "${RUN_DIR}/logs" "${RUN_DIR}/snapshots" 2>/dev/null && rviz_map_error=YES
grep -Rqi "No map received" "${RUN_DIR}/logs" "${RUN_DIR}/snapshots" 2>/dev/null && rviz_no_map_received=YES
if [ "${official_candidate_core_ready}" = "FAIL" ]; then
  rviz_map_error_root="$(map_error_root_from_stage "${last_official_stage}")"
fi

cat >"${RUN_DIR}/summaries/official_candidate_summary.md" <<EOF
# Official Candidate Summary

Generated: $(date -Is)

official_candidate_core_ready=${official_candidate_core_ready}
rviz_map_error=${rviz_map_error}
rviz_no_map_received=${rviz_no_map_received}
rviz_map_error_root=${rviz_map_error_root}
last_snapshot=${RUN_DIR}/snapshots/snapshot_${last_official_stage}.md
gzserver_alive=$(snap_value "${last_official_stage}" gzserver_alive)
gzclient_alive=$(snap_value "${last_official_stage}" gzclient_alive)
rviz_alive=$(snap_value "${last_official_stage}" rviz_alive)
robot_description_topic=$(snap_value "${last_official_stage}" robot_description_topic)
joint_states_topic=$(snap_value "${last_official_stage}" joint_states_topic)
scan_topic=$(snap_value "${last_official_stage}" scan_topic)
odom_topic=$(snap_value "${last_official_stage}" odom_topic)
tf_odom_base_footprint=$(snap_value "${last_official_stage}" tf_odom_base_footprint)
tf_base_footprint_base_link=$(snap_value "${last_official_stage}" tf_base_footprint_base_link)
map_topic=$(snap_value "${last_official_stage}" map_topic)
tf_map_odom=$(snap_value "${last_official_stage}" tf_map_odom)
tf_map_base=$(snap_value "${last_official_stage}" tf_map_base)
nav2_lifecycle_active=$(snap_value "${last_official_stage}" nav2_lifecycle_active)
navigate_to_pose_action=$(snap_value "${last_official_stage}" navigate_to_pose_action)
EOF

split_core_ready=NOT_RUN
if [ "${official_candidate_core_ready}" = "FAIL" ]; then
  GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/host_run_split_fallback_final.sh" >"${RUN_DIR}/logs/split_fallback_stdout.log" 2>&1 || true
  cp "${RUN_DIR}/host_split_fallback_final_summary.md" "${RUN_DIR}/summaries/split_fallback_summary.md" 2>/dev/null || true
  for f in "${RUN_DIR}"/host_split_*.log; do
    [ -e "${f}" ] && cp "${f}" "${RUN_DIR}/logs/$(basename "${f}")" 2>/dev/null || true
  done
  snapshot "after_split"
  if [ "$(summary_value "${RUN_DIR}/summaries/split_fallback_summary.md" host_split_fallback_final)" = "PASS" ] &&
     [ "$(summary_value "${RUN_DIR}/summaries/split_fallback_summary.md" spawn_entity_service)" = "PASS" ] &&
     [ "$(summary_value "${RUN_DIR}/summaries/split_fallback_summary.md" robot_description_topic)" = "PASS" ] &&
     [ "$(summary_value "${RUN_DIR}/summaries/split_fallback_summary.md" joint_states_topic)" = "PASS" ] &&
     [ "$(summary_value "${RUN_DIR}/summaries/split_fallback_summary.md" scan_topic)" = "PASS" ] &&
     [ "$(summary_value "${RUN_DIR}/summaries/split_fallback_summary.md" odom_topic)" = "PASS" ] &&
     [ "$(summary_value "${RUN_DIR}/summaries/split_fallback_summary.md" tf_odom_base_footprint)" = "PASS" ] &&
     [ "$(summary_value "${RUN_DIR}/summaries/split_fallback_summary.md" map_topic)" = "PASS" ] &&
     [ "$(summary_value "${RUN_DIR}/summaries/split_fallback_summary.md" tf_map_base)" = "PASS" ] &&
     [ "$(summary_value "${RUN_DIR}/summaries/split_fallback_summary.md" nav2_lifecycle_active)" = "PASS" ] &&
     [ "$(summary_value "${RUN_DIR}/summaries/split_fallback_summary.md" navigate_to_pose_action)" = "PASS" ]; then
    split_core_ready=PASS
  else
    split_core_ready=FAIL
  fi
  echo "split_core_ready=${split_core_ready}" >>"${RUN_DIR}/summaries/split_fallback_summary.md"
else
  cat >"${RUN_DIR}/summaries/split_fallback_summary.md" <<EOF
# Split Fallback Summary

split_core_ready=NOT_RUN
root_cause=Official candidate reached core readiness.
EOF
fi

final_core_ready=FAIL
if [ "${official_candidate_core_ready}" = "PASS" ] || [ "${split_core_ready}" = "PASS" ]; then
  final_core_ready=PASS
fi

manual_goal_ready_for_explore=FAIL
if [ "${final_core_ready}" = "PASS" ]; then
  ensure_rviz
  GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/host_run_manual_goal_final.sh" >"${RUN_DIR}/logs/manual_goal_stdout.log" 2>&1 || true
  cp "${RUN_DIR}/host_manual_goal_final_summary.md" "${RUN_DIR}/summaries/manual_goal_summary.md" 2>/dev/null || true
  snapshot "after_manual_goal"
  moved="$(summary_value "${RUN_DIR}/summaries/manual_goal_summary.md" odom_moved_distance_m)"
  [ -n "${moved}" ] || moved=0
  if [ "$(summary_value "${RUN_DIR}/summaries/manual_goal_summary.md" manual_goal_accepted)" = "PASS" ] &&
     [ "$(summary_value "${RUN_DIR}/summaries/manual_goal_summary.md" nav2_plan_seen)" = "PASS" ] &&
     { [ "$(summary_value "${RUN_DIR}/summaries/manual_goal_summary.md" cmd_vel_nonzero_seen)" = "PASS" ] || [ "$(summary_value "${RUN_DIR}/summaries/manual_goal_summary.md" cmd_vel_nav_nonzero_seen)" = "PASS" ]; } &&
     awk -v d="${moved}" 'BEGIN {exit !(d >= 0.10)}'; then
    manual_goal_ready_for_explore=PASS
  fi
else
  cat >"${RUN_DIR}/summaries/manual_goal_summary.md" <<EOF
# Manual Goal Summary

manual_goal_result=NOT_RUN
root_cause=Core was not ready.
EOF
fi

if [ "${manual_goal_ready_for_explore}" = "PASS" ]; then
  GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" GROUND_EXPLORE_EXPLORE_SAMPLE_SECONDS=180 bash "${ROOT}/scripts/host_run_explore_lite_final.sh" >"${RUN_DIR}/logs/explore_lite_stdout.log" 2>&1 || true
  cp "${RUN_DIR}/host_explore_lite_final_summary.md" "${RUN_DIR}/summaries/explore_lite_summary.md" 2>/dev/null || true
  snapshot "after_explore_lite"
else
  cat >"${RUN_DIR}/summaries/explore_lite_summary.md" <<EOF
# Explore Lite Summary

explore_result=NOT_RUN
root_cause=Manual goal did not pass the explore gate.
EOF
fi

manual_result="$(summary_value "${RUN_DIR}/summaries/manual_goal_summary.md" host_manual_goal_final)"
[ -n "${manual_result}" ] || manual_result="$(summary_value "${RUN_DIR}/summaries/manual_goal_summary.md" manual_goal_result)"
[ -n "${manual_result}" ] || manual_result=NOT_RUN
explore_result="$(summary_value "${RUN_DIR}/summaries/explore_lite_summary.md" host_explore_lite_final)"
[ -n "${explore_result}" ] || explore_result="$(summary_value "${RUN_DIR}/summaries/explore_lite_summary.md" explore_result)"
[ -n "${explore_result}" ] || explore_result=NOT_RUN

{
  echo "manual_goal_result=${manual_result}"
  echo "explore_result=${explore_result}"
} >>"${RUN_DIR}/summaries/manual_goal_summary.md"

if [ "${explore_result}" = "NOT_RUN" ]; then
  echo "explore_result=NOT_RUN" >>"${RUN_DIR}/summaries/explore_lite_summary.md"
else
  echo "explore_result=${explore_result}" >>"${RUN_DIR}/summaries/explore_lite_summary.md"
fi

GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/analyze_host_full_pipeline_result.sh" "${RUN_DIR}" >"${RUN_DIR}/logs/analyze_host_full_pipeline_result.log" 2>&1 || true
current_blocker="$(grep -h '^current_smallest_blocker=' "${FINAL_SUMMARY}" 2>/dev/null | tail -1 | cut -d= -f2-)"
[ -n "${current_blocker}" ] || current_blocker="unknown"
write_report "${current_blocker}"

GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/export_host_full_visual_explore_package.sh" "${RUN_DIR}" >"${RUN_DIR}/logs/export_host_full_visual_explore_package.log" 2>&1 || true
bash "${ROOT}/scripts/export_ground_debug_package.sh" >"${RUN_DIR}/logs/export_ground_debug_package.log" 2>&1 || true

cat "${FINAL_SUMMARY}" 2>/dev/null || cat <<EOF
HOST_FULL_VISUAL_EXPLORE_PIPELINE_SUMMARY
workspace=${ROOT}
run_dir=${RUN_DIR}
final_core_ready=${final_core_ready}
current_smallest_blocker=${current_blocker}
recommended_next_fix=UNKNOWN
EOF
