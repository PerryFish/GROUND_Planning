#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LATEST="${ROOT}/test-log/latest"
RVIZ_CONFIG="${ROOT}/rviz/ground_explore_v4_visual.rviz"
LOG="${LATEST}/rviz_host_visual_v2.log"
PID_FILE="${LATEST}/rviz_host_visual_v2.pid"
SUMMARY="${LATEST}/rviz_host_visual_v2_summary.md"
REPORT="${ROOT}/reports/H5_rviz_host_visual_v2.md"

mkdir -p "${LATEST}" "${ROOT}/reports" "${ROOT}/rviz"
# shellcheck disable=SC1091
source "${ROOT}/scripts/env_ground_explore_host_visual_v2.sh" >"${LATEST}/rviz_host_visual_v2_env.log" 2>&1 || true

display_available="FAIL"
[ -n "${DISPLAY:-}" ] && display_available="PASS"

if [ "${display_available}" = "PASS" ]; then
  rviz2 -d "${RVIZ_CONFIG}" >"${LOG}" 2>&1 &
  RVIZ_PID=$!
  echo "${RVIZ_PID}" >"${PID_FILE}"
else
  RVIZ_PID=""
  : >"${LOG}"
fi

sleep 20

topic_exists() { timeout 5 ros2 topic list 2>/dev/null | grep -Fxq "$1"; }
tf_ok() { timeout 6 ros2 run tf2_ros tf2_echo "$1" "$2" >/tmp/ground_explore_h5_tf.$$ 2>&1 && grep -q "Translation:" /tmp/ground_explore_h5_tf.$$; }

rviz_pid_alive="FAIL"
[ -n "${RVIZ_PID}" ] && ps -p "${RVIZ_PID}" >/dev/null 2>&1 && rviz_pid_alive="PASS"
robot_description_topic="$(topic_exists "/robot_description" && echo PASS || echo FAIL)"
joint_states_topic="$(topic_exists "/joint_states" && echo PASS || echo FAIL)"
tf_map_base="$(tf_ok map base_footprint && echo PASS || echo FAIL)"
map_topic="$(topic_exists "/map" && echo PASS || echo FAIL)"
scan_topic="$(topic_exists "/scan" && echo PASS || echo FAIL)"
fixed_frame_error="$(grep -Eiq "Fixed Frame.*does not exist|No tf data|Frame \\[map\\].*does not exist" "${LOG}" && echo YES || echo NO)"
robotmodel_error="$(grep -Eiq "RobotModel|robot_description" "${LOG}" && grep -Eiq "Error|Failed|Could not|No transform" "${LOG}" && echo YES || echo NO)"

rviz_robotmodel_visible_likely="FAIL"
if [ "${rviz_pid_alive}" = "PASS" ] && [ "${robot_description_topic}" = "PASS" ] && [ "${joint_states_topic}" = "PASS" ] && [ "${tf_map_base}" = "PASS" ]; then
  rviz_robotmodel_visible_likely="PASS"
fi

rviz_host_visual_v2="FAIL"
root_cause="RViz or RobotModel prerequisites are incomplete."
if [ "${display_available}" = "FAIL" ]; then
  rviz_host_visual_v2="FAIL"
  root_cause="DISPLAY is not available."
elif [ "${rviz_robotmodel_visible_likely}" = "PASS" ]; then
  rviz_host_visual_v2="PASS"
  root_cause="RViz is alive and RobotModel prerequisites are present."
elif [ "${rviz_pid_alive}" = "PASS" ]; then
  rviz_host_visual_v2="PARTIAL"
  root_cause="RViz is alive but RobotModel prerequisites are incomplete."
fi

cat >"${SUMMARY}" <<EOF
# RViz Host Visual v2 Summary

Generated: $(date -Is)

display_available=${display_available}
rviz_pid_alive=${rviz_pid_alive}
robot_description_topic=${robot_description_topic}
joint_states_topic=${joint_states_topic}
tf_map_base=${tf_map_base}
map_topic=${map_topic}
scan_topic=${scan_topic}
fixed_frame_error=${fixed_frame_error}
robotmodel_error=${robotmodel_error}
rviz_robotmodel_visible_likely=${rviz_robotmodel_visible_likely}
rviz_host_visual_v2=${rviz_host_visual_v2}
root_cause=${root_cause}
EOF

cat >"${REPORT}" <<EOF
# H5 RViz Host Visual v2

Generated: $(date -Is)

$(cat "${SUMMARY}")

rviz_config=${RVIZ_CONFIG}
log=${LOG}
EOF

cat "${SUMMARY}"
