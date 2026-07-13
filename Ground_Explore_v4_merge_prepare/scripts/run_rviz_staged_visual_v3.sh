#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LATEST="${ROOT}/test-log/latest"
RVIZ_CONFIG="${ROOT}/rviz/ground_explore_v4_visual.rviz"
LOG="${LATEST}/rviz_staged_visual_v3.log"
SUMMARY="${LATEST}/rviz_staged_visual_v3_summary.md"
REPORT="${ROOT}/reports/T4_rviz_staged_visual_v3.md"

mkdir -p "${LATEST}/ros-log" "${LATEST}/ros-home" "${ROOT}/reports" "${ROOT}/rviz"
# shellcheck disable=SC1091
source "${ROOT}/scripts/env_ground_explore_host_visual_v2.sh" >"${LATEST}/rviz_staged_visual_v3_env.log" 2>&1 || true
export ROS_LOG_DIR="${LATEST}/ros-log"
export ROS_HOME="${LATEST}/ros-home"
export ROS2CLI_NO_DAEMON=1

topic_exists() { timeout 5 ros2 topic list 2>/dev/null | grep -Fxq "$1"; }
tf_ok() { timeout 6 ros2 run tf2_ros tf2_echo "$1" "$2" >/tmp/ground_explore_t4_tf.$$ 2>&1 && grep -q "Translation:" /tmp/ground_explore_t4_tf.$$; }

rviz2 -d "${RVIZ_CONFIG}" >"${LOG}" 2>&1 &
RVIZ_PID=$!
echo "${RVIZ_PID}" >"${LATEST}/rviz_staged_visual_v3.pid"
sleep 20

rviz_pid_alive="$(ps -p "${RVIZ_PID}" >/dev/null 2>&1 && echo PASS || echo FAIL)"
robot_description_topic="$(topic_exists /robot_description && echo PASS || echo FAIL)"
joint_states_topic="$(topic_exists /joint_states && echo PASS || echo FAIL)"
tf_map_base="$(tf_ok map base_footprint && echo PASS || echo FAIL)"
rviz_fixed_frame_map=UNKNOWN
grep -Eiq "Fixed Frame.*does not exist|Frame \\[map\\].*does not exist|No tf data" "${LOG}" && rviz_fixed_frame_map=FAIL
[ "${rviz_fixed_frame_map}" = "UNKNOWN" ] && rviz_fixed_frame_map=PASS
rviz_robotmodel_visible_likely=FAIL
if [ "${rviz_pid_alive}" = "PASS" ] && [ "${robot_description_topic}" = "PASS" ] && [ "${joint_states_topic}" = "PASS" ] && [ "${tf_map_base}" = "PASS" ]; then
  rviz_robotmodel_visible_likely=PASS
fi
rviz_staged_visual_v3=FAIL
root_cause="RViz RobotModel prerequisites are incomplete."
if [ "${rviz_robotmodel_visible_likely}" = "PASS" ]; then
  rviz_staged_visual_v3=PASS
  root_cause="RViz is alive and RobotModel prerequisites are present."
elif [ "${rviz_pid_alive}" = "PASS" ]; then
  rviz_staged_visual_v3=PARTIAL
fi

cat >"${SUMMARY}" <<EOF
# RViz Staged Visual v3 Summary

Generated: $(date -Is)

rviz_pid_alive=${rviz_pid_alive}
robot_description_topic=${robot_description_topic}
joint_states_topic=${joint_states_topic}
tf_map_base=${tf_map_base}
rviz_fixed_frame_map=${rviz_fixed_frame_map}
rviz_robotmodel_visible_likely=${rviz_robotmodel_visible_likely}
rviz_staged_visual_v3=${rviz_staged_visual_v3}
root_cause=${root_cause}
EOF

cat >"${REPORT}" <<EOF
# T4 RViz Staged Visual v3

Generated: $(date -Is)

$(cat "${SUMMARY}")

log=${LOG}
rviz_config=${RVIZ_CONFIG}
EOF

cat "${SUMMARY}"
