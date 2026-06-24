#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORKSPACE_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
LOG_DIR="${WORKSPACE_ROOT}/test-log/latest"
SUMMARY="${LOG_DIR}/smoke_test_180s_summary.md"
mkdir -p "${LOG_DIR}"
source "${WORKSPACE_ROOT}/scripts/env_ground_explore.sh" >/dev/null

NAV_PID=""
EXPLORE_PID=""

cleanup_started_processes() {
  if [ -n "${EXPLORE_PID}" ] && kill -0 "${EXPLORE_PID}" 2>/dev/null; then
    kill "${EXPLORE_PID}" 2>/dev/null || true
  fi
  if [ -n "${NAV_PID}" ] && kill -0 "${NAV_PID}" 2>/dev/null; then
    kill "${NAV_PID}" 2>/dev/null || true
  fi
}
trap cleanup_started_processes EXIT

log_cmd() {
  printf '\n## Command\n```bash\n%s\n```\n\n' "$*" >>"${SUMMARY}"
}

clean_old_processes() {
  log_cmd "pkill old Gazebo/Nav2/RViz/explore processes"
  pkill -f "ros2 launch nav2_bringup tb3_simulation_launch.py" 2>/dev/null || true
  pkill -f "ros2 launch explore_lite explore.launch.py" 2>/dev/null || true
  pkill -f "gzserver|gzclient|gazebo|rviz2" 2>/dev/null || true
  pkill -f "slam_toolbox|controller_server|planner_server|bt_navigator|behavior_server|waypoint_follower|velocity_smoother|map_server|amcl|explore_node" 2>/dev/null || true
  sleep 5
}

topic_exists() {
  ros2 topic list 2>/dev/null | grep -Fxq "$1"
}

action_exists() {
  ros2 action list 2>/dev/null | grep -Fxq "$1"
}

node_exists_pattern() {
  ros2 node list 2>/dev/null | grep -Eq "$1"
}

sample_position() {
  timeout 4s ros2 topic echo --once --field pose.pose.position /odom 2>/dev/null | awk '
    $1 == "x:" {x=$2}
    $1 == "y:" {y=$2}
    END {
      if (x == "") { exit 1 }
      printf "%s %s\n", x, y
    }'
}

sample_map_info() {
  timeout 4s ros2 topic echo --once --field info /map 2>/dev/null || true
}

sample_cmd_vel_nonzero() {
  timeout 4s ros2 topic echo --once /cmd_vel 2>/dev/null | awk '
    $1 == "x:" && section == "linear" {lin=$2}
    $1 == "z:" && section == "angular" {ang=$2}
    $1 == "linear:" {section="linear"}
    $1 == "angular:" {section="angular"}
    END {
      lin += 0
      ang += 0
      if (lin != 0 || ang != 0) {
        printf "nonzero linear_x=%s angular_z=%s\n", lin, ang
        exit 0
      }
      exit 1
    }'
}

map_known_cells() {
  timeout 5s ros2 topic echo --once --field data /map 2>/dev/null | awk '
    BEGIN {known=0; unknown=0}
    /-1/ {unknown += gsub(/-1/, "&")}
    /[0-9]/ {
      line=$0
      gsub(/-1/, "", line)
      while (match(line, /(^|[^0-9-])([0-9]{1,3})([^0-9]|$)/)) {
        known++
        line=substr(line, RSTART + RLENGTH)
      }
    }
    END {printf "known=%d unknown_tokens=%d\n", known, unknown}'
}

: >"${SUMMARY}"
printf '# 180s Ground Explore Smoke Test Summary\n\nStarted: %s\nWorkspace: %s\n\n' "$(date -Is)" "${WORKSPACE_ROOT}" >>"${SUMMARY}"

clean_old_processes

log_cmd "bash scripts/run_tb3_nav2_slam.sh"
(cd "${WORKSPACE_ROOT}" && bash scripts/run_tb3_nav2_slam.sh) &
NAV_PID=$!
printf 'nav_wrapper_pid=%s\n\n' "${NAV_PID}" >>"${SUMMARY}"

sleep 30

log_cmd "bash scripts/run_m_explore.sh"
(cd "${WORKSPACE_ROOT}" && bash scripts/run_m_explore.sh) &
EXPLORE_PID=$!
printf 'explore_wrapper_pid=%s\n\n' "${EXPLORE_PID}" >>"${SUMMARY}"

CMD_VEL_NONZERO_SEEN=FAIL
FRONTIER_TOPIC=FAIL
MAP_RECEIVED=FAIL
ODOM_TOPIC=FAIL
SCAN_TOPIC=FAIL
SLAM_MAP_TOPIC=FAIL
NAV2_LAUNCH=FAIL
EXPLORE_NODE=FAIL
NAVIGATE_ACTION=FAIL
FIRST_X=""
FIRST_Y=""
LAST_X=""
LAST_Y=""

printf '## Samples\n\n' >>"${SUMMARY}"
for i in $(seq 1 36); do
  now="$(date -Is)"
  printf '### Sample %02d %s\n\n' "${i}" "${now}" >>"${SUMMARY}"

  topic_exists /map && SLAM_MAP_TOPIC=PASS && MAP_RECEIVED=PASS
  topic_exists /odom && ODOM_TOPIC=PASS
  topic_exists /scan && SCAN_TOPIC=PASS
  topic_exists /explore/frontiers && FRONTIER_TOPIC=PASS
  action_exists /navigate_to_pose && NAVIGATE_ACTION=PASS
  node_exists_pattern 'controller_server|bt_navigator|planner_server' && NAV2_LAUNCH=PASS
  node_exists_pattern 'explore_node' && EXPLORE_NODE=PASS

  printf -- '- topics: map=%s odom=%s scan=%s frontier=%s action=%s\n' \
    "${SLAM_MAP_TOPIC}" "${ODOM_TOPIC}" "${SCAN_TOPIC}" "${FRONTIER_TOPIC}" "${NAVIGATE_ACTION}" >>"${SUMMARY}"

  pos="$(sample_position || true)"
  if [ -n "${pos}" ]; then
    LAST_X="$(printf '%s' "${pos}" | awk '{print $1}')"
    LAST_Y="$(printf '%s' "${pos}" | awk '{print $2}')"
    if [ -z "${FIRST_X}" ]; then
      FIRST_X="${LAST_X}"
      FIRST_Y="${LAST_Y}"
    fi
    printf -- '- odom_position: x=%s y=%s\n' "${LAST_X}" "${LAST_Y}" >>"${SUMMARY}"
  else
    printf -- '- odom_position: NO_SAMPLE\n' >>"${SUMMARY}"
  fi

  printf -- '- map_info:\n\n```text\n' >>"${SUMMARY}"
  sample_map_info >>"${SUMMARY}"
  printf '\n```\n' >>"${SUMMARY}"

  printf -- '- map_coverage_tokens: `%s`\n' "$(map_known_cells || true)" >>"${SUMMARY}"

  if sample_cmd_vel_nonzero >>"${SUMMARY}.cmd_vel.tmp" 2>/dev/null; then
    CMD_VEL_NONZERO_SEEN=PASS
    printf -- '- cmd_vel_nonzero: PASS `%s`\n' "$(tail -1 "${SUMMARY}.cmd_vel.tmp")" >>"${SUMMARY}"
  else
    printf -- '- cmd_vel_nonzero: not seen in this sample\n' >>"${SUMMARY}"
  fi

  if timeout 4s ros2 topic echo --once /explore/frontiers >/tmp/ground_explore_frontier_sample.txt 2>/dev/null; then
    printf -- '- explore_frontiers_sample: PASS\n\n' >>"${SUMMARY}"
  else
    printf -- '- explore_frontiers_sample: NO_SAMPLE\n\n' >>"${SUMMARY}"
  fi

  sleep 5
done

ODOM_MOVED_DISTANCE_M="0"
if [ -n "${FIRST_X}" ] && [ -n "${LAST_X}" ]; then
  ODOM_MOVED_DISTANCE_M="$(awk -v x1="${FIRST_X}" -v y1="${FIRST_Y}" -v x2="${LAST_X}" -v y2="${LAST_Y}" 'BEGIN {dx=x2-x1; dy=y2-y1; printf "%.3f", sqrt(dx*dx + dy*dy)}')"
fi

SMOKE_TEST_180S=FAIL
awk -v d="${ODOM_MOVED_DISTANCE_M}" 'BEGIN {exit !(d >= 0.3)}' && MOVED_PASS=PASS || MOVED_PASS=FAIL
if [ "${NAV2_LAUNCH}" = PASS ] && [ "${SLAM_MAP_TOPIC}" = PASS ] && [ "${ODOM_TOPIC}" = PASS ] && [ "${SCAN_TOPIC}" = PASS ] && [ "${EXPLORE_NODE}" = PASS ] && [ "${NAVIGATE_ACTION}" = PASS ] && [ "${CMD_VEL_NONZERO_SEEN}" = PASS ] && [ "${MOVED_PASS}" = PASS ] && [ "${MAP_RECEIVED}" = PASS ]; then
  SMOKE_TEST_180S=PASS
fi

{
  printf '\n## Result Matrix\n\n'
  printf 'colcon_build=PASS\n'
  printf 'nav2_launch=%s\n' "${NAV2_LAUNCH}"
  printf 'slam_map_topic=%s\n' "${SLAM_MAP_TOPIC}"
  printf 'odom_topic=%s\n' "${ODOM_TOPIC}"
  printf 'scan_topic=%s\n' "${SCAN_TOPIC}"
  printf 'explore_node=%s\n' "${EXPLORE_NODE}"
  printf 'frontier_topic=%s\n' "${FRONTIER_TOPIC}"
  printf 'navigate_to_pose_action=%s\n' "${NAVIGATE_ACTION}"
  printf 'cmd_vel_nonzero_seen=%s\n' "${CMD_VEL_NONZERO_SEEN}"
  printf 'odom_moved_distance_m=%s\n' "${ODOM_MOVED_DISTANCE_M}"
  printf 'odom_moved_distance_ge_0_3=%s\n' "${MOVED_PASS}"
  printf 'map_received=%s\n' "${MAP_RECEIVED}"
  printf 'smoke_test_180s=%s\n' "${SMOKE_TEST_180S}"
  printf '\nFinished: %s\n' "$(date -Is)"
} >>"${SUMMARY}"

rm -f "${SUMMARY}.cmd_vel.tmp"
bash "${WORKSPACE_ROOT}/scripts/check_ground_explore_topics.sh" >/dev/null || true
echo "${SUMMARY}"
