#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LATEST="${ROOT}/test-log/latest"
RVIZ_DIR="${ROOT}/rviz"
RVIZ_CONFIG="${RVIZ_DIR}/ground_explore_v4_visual.rviz"
LOG="${LATEST}/rviz_visual_clean.log"
PID_FILE="${LATEST}/rviz_visual_clean.pid"
SUMMARY="${LATEST}/rviz_visual_clean_summary.md"
REPORT="${ROOT}/reports/W4_rviz_robotmodel_visual_check.md"

mkdir -p "${LATEST}" "${RVIZ_DIR}" "${ROOT}/reports"

if [ -r "${ROOT}/config/selected_visual_rmw.env" ]; then
  # shellcheck disable=SC1091
  source "${ROOT}/config/selected_visual_rmw.env" || true
fi
if [ "${selected_visual_rmw:-FAST_DDS_UDP_ONLY}" = "CYCLONEDDS" ]; then
  export GROUND_EXPLORE_VISUAL_RMW=rmw_cyclonedds_cpp
else
  export GROUND_EXPLORE_VISUAL_RMW=rmw_fastrtps_cpp
fi

# shellcheck disable=SC1091
source "${ROOT}/scripts/env_ground_explore_clean_visual.sh" >"${LATEST}/rviz_visual_clean_env.log" 2>&1 || true

if [ ! -r "${RVIZ_CONFIG}" ]; then
  cat >"${RVIZ_CONFIG}" <<'EOF'
Panels:
  - Class: rviz_common/Displays
    Name: Displays
  - Class: rviz_common/Selection
    Name: Selection
Visualization Manager:
  Class: ""
  Displays:
    - Alpha: 0.5
      Cell Size: 1
      Class: rviz_default_plugins/Grid
      Color: 160; 160; 164
      Enabled: true
      Name: Grid
      Reference Frame: <Fixed Frame>
    - Class: rviz_default_plugins/TF
      Enabled: true
      Frame Timeout: 15
      Name: TF
      Show Arrows: true
      Show Axes: true
      Show Names: true
    - Class: rviz_default_plugins/RobotModel
      Description Topic:
        Value: /robot_description
      Enabled: true
      Name: RobotModel
      TF Prefix: ""
      Update Interval: 0
      Visual Enabled: true
    - Alpha: 0.7
      Class: rviz_default_plugins/Map
      Enabled: true
      Name: Map
      Topic:
        Value: /map
    - Class: rviz_default_plugins/LaserScan
      Enabled: true
      Name: LaserScan
      Size (m): 0.03
      Topic:
        Value: /scan
    - Class: rviz_default_plugins/Odometry
      Enabled: true
      Name: Odometry
      Topic:
        Value: /odom
    - Class: rviz_default_plugins/Path
      Enabled: true
      Name: Plan
      Topic:
        Value: /plan
    - Class: rviz_default_plugins/MarkerArray
      Enabled: true
      Name: Explore Frontiers
      Topic:
        Value: /explore/frontiers
    - Alpha: 0.35
      Class: rviz_default_plugins/Map
      Enabled: true
      Name: Global Costmap
      Topic:
        Value: /global_costmap/costmap
    - Alpha: 0.35
      Class: rviz_default_plugins/Map
      Enabled: true
      Name: Local Costmap
      Topic:
        Value: /local_costmap/costmap
  Enabled: true
  Global Options:
    Background Color: 48; 48; 48
    Fixed Frame: map
    Frame Rate: 30
  Name: root
  Tools:
    - Class: rviz_default_plugins/Interact
    - Class: rviz_default_plugins/MoveCamera
    - Class: rviz_default_plugins/Select
    - Class: rviz_default_plugins/SetInitialPose
      Topic:
        Value: /initialpose
    - Class: rviz_default_plugins/SetGoal
      Topic:
        Value: /goal_pose
  Value: true
Window Geometry:
  Height: 900
  Width: 1400
EOF
fi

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

rviz_pid_alive="FAIL"
if [ -n "${RVIZ_PID}" ] && ps -p "${RVIZ_PID}" >/dev/null 2>&1; then rviz_pid_alive="PASS"; fi
rviz_glx_error="$(grep -Eiq "GLX|OpenGL.*failed|Could not initialize OpenGL|BadValue" "${LOG}" && echo YES || echo NO)"
rviz_fixed_frame_map="UNKNOWN"
if grep -Eiq "Fixed Frame.*map|Frame \\[map\\]" "${LOG}"; then rviz_fixed_frame_map="PASS"; fi
if grep -Eiq "Fixed Frame.*does not exist|No tf data|Frame \\[map\\].*does not exist" "${LOG}"; then rviz_fixed_frame_map="FAIL"; fi

topic_exists() { timeout 5 ros2 topic list 2>/dev/null | grep -Fxq "$1"; }
tf_ok() { timeout 6 ros2 run tf2_ros tf2_echo "$1" "$2" >/tmp/ground_explore_rviz_tf.$$ 2>&1 && grep -q "Translation:" /tmp/ground_explore_rviz_tf.$$; }

robot_description_topic="$(topic_exists "/robot_description" && echo PASS || echo FAIL)"
joint_states_topic="$(topic_exists "/joint_states" && echo PASS || echo FAIL)"
map_topic="$(topic_exists "/map" && echo PASS || echo FAIL)"
scan_topic="$(topic_exists "/scan" && echo PASS || echo FAIL)"
tf_map_base="FAIL"
if tf_ok map base_footprint || tf_ok map base_link; then tf_map_base="PASS"; fi

rviz_robotmodel_visible_likely="FAIL"
if [ "${rviz_pid_alive}" = "PASS" ] && [ "${robot_description_topic}" = "PASS" ] && [ "${joint_states_topic}" = "PASS" ] && [ "${tf_map_base}" = "PASS" ]; then
  rviz_robotmodel_visible_likely="PASS"
fi

rviz_visual_clean="FAIL"
root_cause="RViz did not have enough RobotModel/TF evidence."
if [ "${display_available}" = "FAIL" ]; then
  rviz_visual_clean="DISPLAY_LIMITATION"
  root_cause="DISPLAY is not available in this shell."
elif [ "${rviz_robotmodel_visible_likely}" = "PASS" ]; then
  rviz_visual_clean="PASS"
  root_cause="RViz process is alive and RobotModel prerequisites are present."
elif [ "${rviz_pid_alive}" = "PASS" ]; then
  rviz_visual_clean="PARTIAL"
  root_cause="RViz is alive but RobotModel prerequisites are incomplete."
fi

cat >"${SUMMARY}" <<EOF
# RViz Visual Clean Summary

Generated: $(date -Is)

display_available=${display_available}
rviz_pid_alive=${rviz_pid_alive}
rviz_glx_error=${rviz_glx_error}
rviz_fixed_frame_map=${rviz_fixed_frame_map}
robot_description_topic=${robot_description_topic}
joint_states_topic=${joint_states_topic}
tf_map_base=${tf_map_base}
map_topic=${map_topic}
scan_topic=${scan_topic}
rviz_robotmodel_visible_likely=${rviz_robotmodel_visible_likely}
rviz_visual_clean=${rviz_visual_clean}
root_cause=${root_cause}
EOF

cat >"${REPORT}" <<EOF
# W4 RViz RobotModel Visual Check

Generated: $(date -Is)

$(cat "${SUMMARY}")

rviz_config=${RVIZ_CONFIG}
log=${LOG}
pid_file=${PID_FILE}
EOF

cat "${SUMMARY}"
