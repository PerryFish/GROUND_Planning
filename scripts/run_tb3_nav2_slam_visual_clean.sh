#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
RUN_ID="$(date +%Y%m%d_%H%M%S)_visual_clean"
RUN_DIR="${ROOT}/test-log/${RUN_ID}"
LATEST="${ROOT}/test-log/latest"
SUMMARY="${LATEST}/tb3_nav2_slam_visual_clean_summary.md"
REPORT="${ROOT}/reports/W3_visual_clean_core_startup.md"
LOG="${LATEST}/tb3_nav2_slam_visual_clean.log"
PID_FILE="${LATEST}/tb3_nav2_slam_visual_clean.pid"

mkdir -p "${RUN_DIR}" "${ROOT}/reports"
rm -f "${LATEST}"
ln -s "${RUN_DIR}" "${LATEST}"
mkdir -p "${LATEST}/home" "${LATEST}/ros-log" "${LATEST}/ros-home"

selected_visual_rmw="FAST_DDS_UDP_ONLY"
if [ -r "${ROOT}/config/selected_visual_rmw.env" ]; then
  # shellcheck disable=SC1091
  source "${ROOT}/config/selected_visual_rmw.env" || true
fi
[ -n "${selected_visual_rmw}" ] || selected_visual_rmw="FAST_DDS_UDP_ONLY"

if [ "${selected_visual_rmw}" = "CYCLONEDDS" ]; then
  export GROUND_EXPLORE_VISUAL_RMW=rmw_cyclonedds_cpp
else
  export GROUND_EXPLORE_VISUAL_RMW=rmw_fastrtps_cpp
  selected_visual_rmw="FAST_DDS_UDP_ONLY"
fi

# shellcheck disable=SC1091
source "${ROOT}/scripts/env_ground_explore_clean_visual.sh" >"${LATEST}/visual_clean_env.log" 2>&1 || true

{
  echo "run_id=${RUN_ID}"
  echo "start_time=$(date -Is)"
  echo "selected_visual_rmw=${selected_visual_rmw}"
  echo "ROS_DOMAIN_ID=${ROS_DOMAIN_ID:-}"
  echo "RMW_IMPLEMENTATION=${RMW_IMPLEMENTATION:-}"
  echo "GROUND_EXPLORE_CLEAN_GAZEBO_PATH=1"
} >"${LATEST}/visual_clean_run_context.txt"

pkill -f "explore.launch.py" || true
pkill -f "tb3_simulation_launch.py" || true
pkill -f "gzserver" || true
pkill -f "gzclient" || true
pkill -f "gazebo" || true
sleep 2

{
  echo "===== stale /dev/shm before cleanup ====="
  ls -la /dev/shm 2>/dev/null | grep -Ei "fastrtps|fastdds|rtps|port" || true
  find /dev/shm -maxdepth 1 -user "${USER}" -type f 2>/dev/null | grep -Ei "fastrtps|fastdds|rtps|port" | xargs -r rm -f || true
  echo "===== stale /dev/shm after cleanup ====="
  ls -la /dev/shm 2>/dev/null | grep -Ei "fastrtps|fastdds|rtps|port" || true
} >"${LATEST}/fastdds_shm_cleanup.log" 2>&1

ros2 launch nav2_bringup tb3_simulation_launch.py slam:=True headless:=False use_rviz:=False >"${LOG}" 2>&1 &
LAUNCH_PID=$!
echo "${LAUNCH_PID}" >"${PID_FILE}"

node_exists() { timeout 5 ros2 node list 2>/dev/null | grep -Fxq "$1"; }
topic_exists() { timeout 5 ros2 topic list 2>/dev/null | grep -Fxq "$1"; }
service_exists() { timeout 5 ros2 service list 2>/dev/null | grep -Fxq "$1"; }
action_exists() { timeout 5 ros2 action list 2>/dev/null | grep -Fxq "$1"; }
topic_has_publisher() { timeout 5 ros2 topic info "$1" -v 2>/dev/null | grep -Eq "Publisher count: [1-9]|Node name:"; }
tf_ok() { timeout 6 ros2 run tf2_ros tf2_echo "$1" "$2" >/tmp/ground_explore_tf_check.$$ 2>&1 && grep -q "Translation:" /tmp/ground_explore_tf_check.$$; }
lifecycle_active() { timeout 5 ros2 lifecycle get "$1" 2>/dev/null | grep -qi "active"; }

for _ in $(seq 1 18); do
  sleep 5
  if node_exists "/gazebo" && topic_exists "/scan" && topic_exists "/odom" && topic_exists "/tf" && action_exists "/navigate_to_pose"; then
    if lifecycle_active "/controller_server" && lifecycle_active "/planner_server" && lifecycle_active "/bt_navigator"; then
      break
    fi
  fi
done

launch_pid_alive="$(ps -p "${LAUNCH_PID}" >/dev/null 2>&1 && echo PASS || echo FAIL)"
gzserver_alive="$(pgrep -af "gzserver" >/dev/null 2>&1 && echo PASS || echo FAIL)"
gzclient_alive="$(pgrep -af "gzclient|gazebo" >/dev/null 2>&1 && echo PASS || echo FAIL)"
gazebo_node="$(node_exists "/gazebo" && echo PASS || echo FAIL)"
spawn_entity_service="$(service_exists "/spawn_entity" && echo PASS || echo FAIL)"
robot_state_publisher="$(node_exists "/robot_state_publisher" && echo PASS || echo FAIL)"
turtlebot3_diff_drive="$(node_exists "/turtlebot3_diff_drive" && echo PASS || echo FAIL)"
turtlebot3_laserscan="$(node_exists "/turtlebot3_laserscan" && echo PASS || echo FAIL)"
turtlebot3_joint_state="$(node_exists "/turtlebot3_joint_state" && echo PASS || echo FAIL)"
joint_states_topic="$(topic_exists "/joint_states" && echo PASS || echo FAIL)"
robot_description_topic="$(topic_exists "/robot_description" && echo PASS || echo FAIL)"
scan_topic="$(topic_exists "/scan" && echo PASS || echo FAIL)"
odom_topic="$(topic_exists "/odom" && echo PASS || echo FAIL)"
tf_topic="$(topic_exists "/tf" && echo PASS || echo FAIL)"
tf_static_topic="$(topic_exists "/tf_static" && echo PASS || echo FAIL)"
clock_topic="$(topic_exists "/clock" && echo PASS || echo FAIL)"
map_topic="$(topic_exists "/map" && echo PASS || echo FAIL)"
tf_map_odom="$(tf_ok map odom && echo PASS || echo FAIL)"
tf_odom_base_footprint="$(tf_ok odom base_footprint && echo PASS || echo FAIL)"
tf_base_footprint_base_link="$(tf_ok base_footprint base_link && echo PASS || echo FAIL)"
tf_map_base="FAIL"
if tf_ok map base_footprint || tf_ok map base_link; then
  tf_map_base="PASS"
fi
controller_server_node="$(node_exists "/controller_server" && echo PASS || echo FAIL)"
planner_server_node="$(node_exists "/planner_server" && echo PASS || echo FAIL)"
bt_navigator_node="$(node_exists "/bt_navigator" && echo PASS || echo FAIL)"
nav2_lifecycle_active="FAIL"
if lifecycle_active "/controller_server" && lifecycle_active "/planner_server" && lifecycle_active "/bt_navigator"; then
  nav2_lifecycle_active="PASS"
fi
navigate_to_pose_action="$(action_exists "/navigate_to_pose" && echo PASS || echo FAIL)"

spawn_evidence=0
grep -q "Successfully spawned entity \\[turtlebot3_waffle\\]" "${LOG}" 2>/dev/null && spawn_evidence=$((spawn_evidence + 1))
if [ "${turtlebot3_diff_drive}" = "PASS" ] || [ "${turtlebot3_laserscan}" = "PASS" ] || [ "${turtlebot3_joint_state}" = "PASS" ]; then spawn_evidence=$((spawn_evidence + 1)); fi
topic_has_publisher "/scan" && spawn_evidence=$((spawn_evidence + 1))
topic_has_publisher "/odom" && spawn_evidence=$((spawn_evidence + 1))
[ "${tf_odom_base_footprint}" = "PASS" ] && spawn_evidence=$((spawn_evidence + 1))
turtlebot_spawned="FAIL"
[ "${spawn_evidence}" -ge 2 ] && turtlebot_spawned="PASS"

fastdds_shm_error="$(grep -Eiq "RTPS_TRANSPORT_SHM|open_and_lock_file|Failed init_port" "${LOG}" && echo YES || echo NO)"
gzserver_exit_255="$(grep -Eiq "gzserver.*process has died|exit code 255" "${LOG}" && echo YES || echo NO)"

rviz_robotmodel_should_be_visible="FAIL"
if [ "${robot_description_topic}" = "PASS" ] && [ "${joint_states_topic}" = "PASS" ] && [ "${tf_map_base}" = "PASS" ]; then
  rviz_robotmodel_should_be_visible="PASS"
fi

visual_core_ready="FAIL"
if [ "${gzserver_alive}" = "PASS" ] && [ "${gazebo_node}" = "PASS" ] && [ "${turtlebot_spawned}" = "PASS" ] && [ "${robot_state_publisher}" = "PASS" ] && [ "${joint_states_topic}" = "PASS" ] && [ "${robot_description_topic}" = "PASS" ] && [ "${scan_topic}" = "PASS" ] && [ "${odom_topic}" = "PASS" ] && [ "${tf_map_base}" = "PASS" ] && [ "${nav2_lifecycle_active}" = "PASS" ] && [ "${navigate_to_pose_action}" = "PASS" ]; then
  visual_core_ready="PASS"
elif [ "${gzserver_alive}" = "PASS" ] && [ "${gazebo_node}" = "PASS" ] && [ "${scan_topic}" = "PASS" ] && [ "${odom_topic}" = "PASS" ] && [ "${tf_topic}" = "PASS" ]; then
  visual_core_ready="PARTIAL"
fi

root_cause="Visual core is ready for RViz/manual goal."
if [ "${visual_core_ready}" != "PASS" ]; then
  root_cause="Visual core is not fully ready; inspect failed Gazebo spawn, TF, RobotModel, or Nav2 lifecycle checks in this summary and log."
fi

cat >"${SUMMARY}" <<EOF
# TB3 Nav2 SLAM Visual Clean Summary

Generated: $(date -Is)
run_id=${RUN_ID}
pid=${LAUNCH_PID}

selected_visual_rmw=${selected_visual_rmw}
fastdds_shm_error=${fastdds_shm_error}
launch_pid_alive=${launch_pid_alive}
gzserver_alive=${gzserver_alive}
gzclient_alive=${gzclient_alive}
gzserver_exit_255=${gzserver_exit_255}
gazebo_node=${gazebo_node}
spawn_entity_service=${spawn_entity_service}
turtlebot_spawned=${turtlebot_spawned}
robot_state_publisher=${robot_state_publisher}
turtlebot3_diff_drive=${turtlebot3_diff_drive}
turtlebot3_laserscan=${turtlebot3_laserscan}
joint_states_topic=${joint_states_topic}
robot_description_topic=${robot_description_topic}
scan_topic=${scan_topic}
odom_topic=${odom_topic}
tf_topic=${tf_topic}
tf_static_topic=${tf_static_topic}
clock_topic=${clock_topic}
map_topic=${map_topic}
tf_map_odom=${tf_map_odom}
tf_odom_base_footprint=${tf_odom_base_footprint}
tf_base_footprint_base_link=${tf_base_footprint_base_link}
tf_map_base=${tf_map_base}
controller_server_node=${controller_server_node}
planner_server_node=${planner_server_node}
bt_navigator_node=${bt_navigator_node}
nav2_lifecycle_active=${nav2_lifecycle_active}
navigate_to_pose_action=${navigate_to_pose_action}
rviz_robotmodel_should_be_visible=${rviz_robotmodel_should_be_visible}
visual_core_ready=${visual_core_ready}
root_cause=${root_cause}
EOF

cat >"${REPORT}" <<EOF
# W3 Visual Clean Core Startup

Generated: $(date -Is)

$(cat "${SUMMARY}")

log=${LOG}
pid_file=${PID_FILE}
EOF

cat "${SUMMARY}"
