#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
STAMP="$(date +%Y%m%d_%H%M%S)"
RUN_DIR="${ROOT}/test-log/${STAMP}"
LATEST="${ROOT}/test-log/latest"
SAMPLE_LOG="${LATEST}/smoke_test_180s_samples.md"
SUMMARY="${LATEST}/smoke_test_180s_summary.md"

mkdir -p "${RUN_DIR}"
rm -rf "${LATEST}"
ln -s "${RUN_DIR}" "${LATEST}"

# shellcheck disable=SC1091
source "${ROOT}/scripts/env_ground_explore.sh" >"${LATEST}/env.log" 2>&1

{
  echo "# Ground Explore V4 Smoke Test 180s Samples"
  echo
  echo "Generated: $(date -Iseconds)"
  echo
  echo "## Cleanup Commands"
  echo '```bash'
  echo 'pkill -f "tb3_simulation_launch.py" || true'
  echo 'pkill -f "explore.launch.py" || true'
  echo 'pkill -f "gzserver" || true'
  echo 'pkill -f "gzclient" || true'
  echo 'pkill -f "gazebo" || true'
  echo 'pkill -f "rviz2" || true'
  echo '```'
} >"${SAMPLE_LOG}"

pkill -f "tb3_simulation_launch.py" || true
pkill -f "explore.launch.py" || true
pkill -f "gzserver" || true
pkill -f "gzclient" || true
pkill -f "gazebo" || true
pkill -f "rviz2" || true
sleep 3

bash "${ROOT}/scripts/run_tb3_nav2_slam.sh" >>"${SAMPLE_LOG}" 2>&1 || true
sleep 45
bash "${ROOT}/scripts/check_ground_explore_topics.sh" >>"${SAMPLE_LOG}" 2>&1 || true
if timeout 8 ros2 pkg prefix explore_lite >>"${SAMPLE_LOG}" 2>&1; then
  bash "${ROOT}/scripts/run_m_explore.sh" >>"${SAMPLE_LOG}" 2>&1 || true
else
  {
    echo
    echo "## m_explore_start_skipped"
    echo "explore_lite package is unavailable; run_m_explore.sh would only wait for missing prerequisites."
    echo "command_skipped=bash ${ROOT}/scripts/run_m_explore.sh"
  } >>"${SAMPLE_LOG}"
  {
    echo "# run_m_explore"
    echo "Generated: $(date -Iseconds)"
    echo "m_explore_start=FAIL"
    echo "reason=explore_lite package unavailable"
  } >"${LATEST}/m_explore.log"
fi

nav2_launch="FAIL"
slam_map_topic="FAIL"
odom_topic="FAIL"
scan_topic="FAIL"
explore_node="FAIL"
frontier_topic="FAIL"
navigate_to_pose_action="FAIL"
cmd_vel_nonzero_seen="FAIL"
map_received="FAIL"
odom_moved_distance_m="0"
first_x=""
first_y=""
last_x=""
last_y=""
fail_reasons=()

get_topics() { timeout 8 ros2 topic list 2>/dev/null || true; }
get_actions() { timeout 8 ros2 action list 2>/dev/null || true; }
get_nodes() { timeout 8 ros2 node list 2>/dev/null || true; }

sample_odom_xy() {
  local data x y
  printf '%s\n' "${topics:-}" | grep -Fxq /odom || return 1
  data="$(timeout 5 ros2 topic echo /odom --once 2>/dev/null || true)"
  x="$(printf '%s\n' "${data}" | awk '/position:/{f=1} f && /^[[:space:]]*x:/{print $2; exit}')"
  y="$(printf '%s\n' "${data}" | awk '/position:/{f=1} f && /^[[:space:]]*y:/{print $2; exit}')"
  if [ -n "${x}" ] && [ -n "${y}" ]; then
    printf '%s %s\n' "${x}" "${y}"
  fi
}

is_nonzero_cmd_vel() {
  local data nums
  printf '%s\n' "${topics:-}" | grep -Fxq /cmd_vel || return 1
  data="$(timeout 5 ros2 topic echo /cmd_vel --once 2>/dev/null || true)"
  nums="$(printf '%s\n' "${data}" | awk '/linear:/{lin=1; ang=0; next} /angular:/{ang=1; lin=0; next} /^[[:space:]]*(x|z):/{print $2}')"
  printf '%s\n' "${nums}" | awk '{if ($1 > 0.0001 || $1 < -0.0001) found=1} END{exit(found?0:1)}'
}

for i in $(seq 0 5 175); do
  {
    echo
    echo "## sample_${i}s"
    echo "date=$(date -Iseconds)"
    echo "### nodes"
    echo '```text'
    nodes="$(get_nodes)"
    echo "${nodes}" | sed -n '1,80p'
    echo '```'
    echo "### actions"
    echo '```text'
    actions="$(get_actions)"
    echo "${actions}"
    echo '```'
    echo "### topic_presence"
  } >>"${SAMPLE_LOG}"

  topics="$(get_topics)"
  printf '%s\n' "${topics}" >>"${LATEST}/last_topics.txt"
  printf '%s\n' "${nodes}" >>"${LATEST}/last_nodes.txt"
  printf '%s\n' "${actions}" >>"${LATEST}/last_actions.txt"

  printf '%s\n' "${topics}" | grep -Fxq /map && slam_map_topic="PASS"
  printf '%s\n' "${topics}" | grep -Fxq /odom && odom_topic="PASS"
  printf '%s\n' "${topics}" | grep -Fxq /scan && scan_topic="PASS"
  printf '%s\n' "${topics}" | grep -Fxq /explore/frontiers && frontier_topic="PASS"
  printf '%s\n' "${actions}" | grep -Fxq /navigate_to_pose && navigate_to_pose_action="PASS"
  printf '%s\n' "${nodes}" | grep -Eq "explore|explore_lite" && explore_node="PASS"

  xy="$(sample_odom_xy || true)"
  if [ -n "${xy}" ]; then
    last_x="$(printf '%s\n' "${xy}" | awk '{print $1}')"
    last_y="$(printf '%s\n' "${xy}" | awk '{print $2}')"
    if [ -z "${first_x}" ]; then
      first_x="${last_x}"
      first_y="${last_y}"
    fi
  fi

  if printf '%s\n' "${topics}" | grep -Fxq /map && timeout 3 ros2 topic echo /map --once >/dev/null 2>&1; then
    map_received="PASS"
  fi
  if printf '%s\n' "${topics}" | grep -Fxq /explore/frontiers && timeout 3 ros2 topic echo /explore/frontiers --once >/dev/null 2>&1; then
    frontier_topic="PASS"
  fi
  if is_nonzero_cmd_vel; then
    cmd_vel_nonzero_seen="PASS"
  fi

  {
    echo "- /map=${slam_map_topic}"
    echo "- /odom=${odom_topic}"
    echo "- /scan=${scan_topic}"
    echo "- /explore/frontiers=${frontier_topic}"
    echo "- /navigate_to_pose=${navigate_to_pose_action}"
    echo "- cmd_vel_nonzero_seen=${cmd_vel_nonzero_seen}"
    echo "- odom_xy=${last_x:-NA},${last_y:-NA}"
  } >>"${SAMPLE_LOG}"

  sleep 5
done

if [ -n "${first_x}" ] && [ -n "${last_x}" ]; then
  odom_moved_distance_m="$(awk -v x1="${first_x}" -v y1="${first_y}" -v x2="${last_x}" -v y2="${last_y}" 'BEGIN{dx=x2-x1; dy=y2-y1; printf "%.3f", sqrt(dx*dx+dy*dy)}')"
fi

if [ -f "${LATEST}/tb3_nav2_slam.pid" ] && kill -0 "$(cat "${LATEST}/tb3_nav2_slam.pid")" 2>/dev/null; then
  nav2_launch="PASS"
else
  fail_reasons+=("tb3_nav2_slam launch process not running")
fi

[ "${slam_map_topic}" = "PASS" ] || fail_reasons+=("/map topic missing")
[ "${odom_topic}" = "PASS" ] || fail_reasons+=("/odom topic missing")
[ "${scan_topic}" = "PASS" ] || fail_reasons+=("/scan topic missing")
[ "${explore_node}" = "PASS" ] || fail_reasons+=("explore node missing")
[ "${frontier_topic}" = "PASS" ] || fail_reasons+=("frontier topic/message missing")
[ "${navigate_to_pose_action}" = "PASS" ] || fail_reasons+=("/navigate_to_pose action missing")
[ "${cmd_vel_nonzero_seen}" = "PASS" ] || fail_reasons+=("nonzero /cmd_vel not observed")
[ "${map_received}" = "PASS" ] || fail_reasons+=("/map message not received")

smoke="FAIL"
if [ "${nav2_launch}" = "PASS" ] && [ "${slam_map_topic}" = "PASS" ] && [ "${odom_topic}" = "PASS" ] && [ "${scan_topic}" = "PASS" ] && [ "${explore_node}" = "PASS" ] && [ "${frontier_topic}" = "PASS" ] && [ "${navigate_to_pose_action}" = "PASS" ] && [ "${cmd_vel_nonzero_seen}" = "PASS" ] && [ "${map_received}" = "PASS" ]; then
  if awk -v d="${odom_moved_distance_m}" 'BEGIN{exit(d>=0.3?0:1)}'; then
    smoke="PASS"
  else
    smoke="PARTIAL"
    fail_reasons+=("odom moved distance below 0.3 m")
  fi
elif [ "${nav2_launch}" = "PASS" ] || [ "${slam_map_topic}" = "PASS" ] || [ "${odom_topic}" = "PASS" ]; then
  smoke="PARTIAL"
fi

{
  echo "# Ground Explore V4 Smoke Test 180s Summary"
  echo
  echo "Generated: $(date -Iseconds)"
  echo
  echo "nav2_launch=${nav2_launch}"
  echo "slam_map_topic=${slam_map_topic}"
  echo "odom_topic=${odom_topic}"
  echo "scan_topic=${scan_topic}"
  echo "explore_node=${explore_node}"
  echo "frontier_topic=${frontier_topic}"
  echo "navigate_to_pose_action=${navigate_to_pose_action}"
  echo "cmd_vel_nonzero_seen=${cmd_vel_nonzero_seen}"
  echo "odom_moved_distance_m=${odom_moved_distance_m}"
  echo "map_received=${map_received}"
  echo "smoke_test_180s=${smoke}"
  echo
  echo "## Key Failure Reasons"
  if [ "${#fail_reasons[@]}" -eq 0 ]; then
    echo "- none"
  else
    for r in "${fail_reasons[@]}"; do echo "- ${r}"; done
  fi
  echo
  echo "## Next Manual Run Commands"
  echo '```bash'
  echo "cd ${ROOT} && bash scripts/run_tb3_nav2_slam.sh"
  echo "cd ${ROOT} && bash scripts/run_m_explore.sh"
  echo "cd ${ROOT} && bash scripts/run_rviz.sh"
  echo '```'
} >"${SUMMARY}"

echo "${SUMMARY}"
