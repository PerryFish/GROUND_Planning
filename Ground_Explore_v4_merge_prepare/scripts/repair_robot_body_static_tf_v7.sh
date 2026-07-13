#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LATEST="${ROOT}/test-log/latest"
RUN_DIR="${GROUND_EXPLORE_RUN_DIR:-${LATEST}}"
if [ -L "${RUN_DIR}" ]; then RUN_DIR="$(readlink -f "${RUN_DIR}")"; fi
mkdir -p "${RUN_DIR}/logs" "${RUN_DIR}/summaries"
rm -f "${LATEST}"
ln -s "${RUN_DIR}" "${LATEST}"
SUMMARY="${RUN_DIR}/repair_robot_body_static_tf_v7_summary.md"

# shellcheck disable=SC1091
source "${ROOT}/scripts/env_ground_explore_host_final.sh" >"${RUN_DIR}/logs/repair_body_tf_v7_env.log" 2>&1 || true
export HOME="/home/nuaa"

topic_exists() { timeout 5 ros2 topic list 2>/dev/null | grep -Fxq "$1"; }
tf_ok() {
  local parent="$1" child="$2" log="${RUN_DIR}/logs/repair_body_tf_echo_${parent}_${child}.log"
  timeout 10 ros2 run tf2_ros tf2_echo "${parent}" "${child}" >"${log}" 2>&1 && grep -q "Translation:" "${log}"
}

robot_description_before="$(topic_exists /robot_description && echo PASS || echo FAIL)"
joint_states_before="$(topic_exists /joint_states && echo PASS || echo FAIL)"
tf_static_before="$(topic_exists /tf_static && echo PASS || echo FAIL)"
base_static_tf_before="$(tf_ok base_footprint base_link && echo PASS || echo FAIL)"
robot_state_publisher_restarted=NO
static_body_tf_repair=NO

if [ "${robot_description_before}" = "FAIL" ] || [ "${base_static_tf_before}" = "FAIL" ]; then
  if [ -r "${ROOT}/launch/robot_state_publisher_tb3_waffle_v3.launch.py" ]; then
    while read -r pid; do
      [ -n "${pid}" ] || continue
      kill -TERM "${pid}" >/dev/null 2>&1 || true
    done < <(pgrep -f "robot_state_publisher_tb3_waffle_v3.launch.py|robot_state_publisher.*turtlebot3" 2>/dev/null || true)
    sleep 2
    ros2 launch "${ROOT}/launch/robot_state_publisher_tb3_waffle_v3.launch.py" >"${RUN_DIR}/logs/robot_state_publisher_repair_v7.log" 2>&1 &
    echo "$!" >"${RUN_DIR}/robot_state_publisher_repair_v7.pid"
    robot_state_publisher_restarted=YES
    sleep 8
  fi
fi

base_static_tf_after="$(tf_ok base_footprint base_link && echo PASS || echo FAIL)"
if [ "${base_static_tf_after}" = "FAIL" ]; then
  ros2 run tf2_ros static_transform_publisher 0 0 0 0 0 0 base_footprint base_link >"${RUN_DIR}/logs/static_body_tf_repair_v7.log" 2>&1 &
  echo "$!" >"${RUN_DIR}/static_body_tf_repair_v7.pid"
  static_body_tf_repair=YES
  sleep 4
  base_static_tf_after="$(tf_ok base_footprint base_link && echo PASS || echo FAIL)"
fi

result=FAIL
if [ "${base_static_tf_after}" = "PASS" ]; then
  result=PASS
elif [ "${robot_state_publisher_restarted}" = "YES" ] || [ "${static_body_tf_repair}" = "YES" ]; then
  result=PARTIAL
fi

cat >"${SUMMARY}" <<EOF
# Repair Robot Body Static TF V7 Summary

Generated: $(date -Is)
robot_description_before=${robot_description_before}
joint_states_before=${joint_states_before}
tf_static_before=${tf_static_before}
base_static_tf_before=${base_static_tf_before}
robot_state_publisher_restarted=${robot_state_publisher_restarted}
static_body_tf_repair=${static_body_tf_repair}
base_static_tf_after=${base_static_tf_after}
repair_robot_body_static_tf_v7=${result}
EOF
cat "${SUMMARY}"
