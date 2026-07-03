#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
RUN_ID="$(date +%Y%m%d_%H%M%S)_host_visual_v2"
RUN_DIR="${ROOT}/test-log/${RUN_ID}"
LATEST="${ROOT}/test-log/latest"
LOG="${LATEST}/tb3_host_visual_v2.log"
PID_FILE="${LATEST}/tb3_host_visual_v2.pid"
SUMMARY="${LATEST}/tb3_host_visual_v2_summary.md"
REPORT="${ROOT}/reports/H3_tb3_host_visual_v2_startup.md"
SHOW_ARGS="${LATEST}/tb3_host_visual_v2_show_args.log"

mkdir -p "${RUN_DIR}" "${ROOT}/reports"
rm -f "${LATEST}"
ln -s "${RUN_DIR}" "${LATEST}"

# shellcheck disable=SC1091
source "${ROOT}/scripts/env_ground_explore_host_visual_v2.sh" >"${LATEST}/host_visual_v2_env.log" 2>&1 || true

pkill -f "tb3_simulation_launch.py" || true
pkill -f "spawn_entity.py" || true
pkill -x "gzserver" || true
pkill -x "gzclient" || true
pkill -f "/usr/bin/gazebo" || true
pkill -f "gazebo --verbose" || true
sleep 2

if [ "${GROUND_EXPLORE_CLEAN_SHM:-0}" = "1" ]; then
  find /dev/shm -maxdepth 1 -user "${USER}" -type f 2>/dev/null | grep -Ei "fastrtps|fastdds|rtps|port" | xargs -r rm -f || true
fi

ros2 launch nav2_bringup tb3_simulation_launch.py --show-args >"${SHOW_ARGS}" 2>&1 || true

if grep -q "use_rviz" "${SHOW_ARGS}" 2>/dev/null; then
  ros2 launch nav2_bringup tb3_simulation_launch.py slam:=True headless:=False use_rviz:=False >"${LOG}" 2>&1 &
else
  ros2 launch nav2_bringup tb3_simulation_launch.py slam:=True headless:=False >"${LOG}" 2>&1 &
fi
LAUNCH_PID=$!
echo "${LAUNCH_PID}" >"${PID_FILE}"

node_exists() { timeout 5 ros2 node list 2>/dev/null | grep -Fxq "$1"; }
topic_exists() { timeout 5 ros2 topic list 2>/dev/null | grep -Fxq "$1"; }
service_exists() { timeout 5 ros2 service list 2>/dev/null | grep -Fxq "$1"; }
action_exists() { timeout 5 ros2 action list 2>/dev/null | grep -Fxq "$1"; }
topic_has_publisher() { timeout 5 ros2 topic info "$1" -v 2>/dev/null | grep -Eq "Publisher count: [1-9]|Node name:"; }
lifecycle_active() { timeout 5 ros2 lifecycle get "$1" 2>/dev/null | grep -qi "active"; }
tf_ok() { timeout 6 ros2 run tf2_ros tf2_echo "$1" "$2" >/tmp/ground_explore_h3_tf.$$ 2>&1 && grep -q "Translation:" /tmp/ground_explore_h3_tf.$$; }

for _ in $(seq 1 18); do
  sleep 5
  if ! ps -p "${LAUNCH_PID}" >/dev/null 2>&1; then
    break
  fi
  if node_exists "/gazebo" && topic_exists "/scan" && topic_exists "/odom" && topic_exists "/tf" && topic_exists "/map" && action_exists "/navigate_to_pose"; then
    break
  fi
done

launch_exit_code="RUNNING"
if ! ps -p "${LAUNCH_PID}" >/dev/null 2>&1; then
  wait "${LAUNCH_PID}" >/dev/null 2>&1
  launch_exit_code="$?"
fi

env_preserves_real_HOME="$(grep -E '^env_preserves_real_HOME=PASS' "${LATEST}/host_visual_v2_env.log" >/dev/null 2>&1 && echo PASS || echo FAIL)"
fastdds_udp_only_enabled="NO"
if grep -E '^FASTRTPS_DEFAULT_PROFILES_FILE=/.+' "${LATEST}/host_visual_v2_env.log" >/dev/null 2>&1; then
  fastdds_udp_only_enabled="YES"
fi
launch_pid_alive="$(ps -p "${LAUNCH_PID}" >/dev/null 2>&1 && echo PASS || echo FAIL)"
ros2_launch_segfault="NO"
[ "${launch_exit_code}" = "139" ] && ros2_launch_segfault="YES"
grep -Eiq "segmentation fault|segfault|core dumped|段错误" "${LOG}" && ros2_launch_segfault="YES"
ros_log_dir_error="$(grep -Eiq "Read-only file system.*/\\.ros/log|Permission denied.*/\\.ros/log" "${LOG}" "${SHOW_ARGS}" 2>/dev/null && echo YES || echo NO)"
gzserver_alive="$(pgrep -af "gzserver" >/dev/null 2>&1 && echo PASS || echo FAIL)"
gzclient_alive="$(pgrep -af "gzclient|gazebo" >/dev/null 2>&1 && echo PASS || echo FAIL)"
gzserver_exit_255="$(grep -Eiq "gzserver.*process has died|exit code 255" "${LOG}" && echo YES || echo NO)"
gazebo_node="$(node_exists "/gazebo" && echo PASS || echo FAIL)"
spawn_entity_service="$(service_exists "/spawn_entity" && echo PASS || echo FAIL)"
robot_state_publisher="$(node_exists "/robot_state_publisher" && echo PASS || echo FAIL)"
turtlebot3_diff_drive="$(node_exists "/turtlebot3_diff_drive" && echo PASS || echo FAIL)"
turtlebot3_laserscan="$(node_exists "/turtlebot3_laserscan" && echo PASS || echo FAIL)"
robot_description_topic="$(topic_exists "/robot_description" && echo PASS || echo FAIL)"
joint_states_topic="$(topic_exists "/joint_states" && echo PASS || echo FAIL)"
scan_topic="$(topic_exists "/scan" && echo PASS || echo FAIL)"
odom_topic="$(topic_exists "/odom" && echo PASS || echo FAIL)"
tf_topic="$(topic_exists "/tf" && echo PASS || echo FAIL)"
tf_static_topic="$(topic_exists "/tf_static" && echo PASS || echo FAIL)"
clock_topic="$(topic_exists "/clock" && echo PASS || echo FAIL)"
map_topic="$(topic_exists "/map" && echo PASS || echo FAIL)"
slam_toolbox_node="$(node_exists "/slam_toolbox" && echo PASS || echo FAIL)"
tf_map_odom="$(tf_ok map odom && echo PASS || echo FAIL)"
tf_odom_base_footprint="$(tf_ok odom base_footprint && echo PASS || echo FAIL)"
tf_base_footprint_base_link="$(tf_ok base_footprint base_link && echo PASS || echo FAIL)"
tf_map_base="$(tf_ok map base_footprint && echo PASS || echo FAIL)"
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
if [ "${turtlebot3_diff_drive}" = "PASS" ] || [ "${turtlebot3_laserscan}" = "PASS" ]; then spawn_evidence=$((spawn_evidence + 1)); fi
topic_has_publisher "/scan" && spawn_evidence=$((spawn_evidence + 1))
topic_has_publisher "/odom" && spawn_evidence=$((spawn_evidence + 1))
[ "${tf_odom_base_footprint}" = "PASS" ] && spawn_evidence=$((spawn_evidence + 1))
turtlebot_spawned="FAIL"
[ "${spawn_evidence}" -ge 2 ] && turtlebot_spawned="PASS"

rviz_robotmodel_should_be_visible="FAIL"
if [ "${robot_description_topic}" = "PASS" ] && [ "${joint_states_topic}" = "PASS" ] && [ "${tf_map_base}" = "PASS" ]; then
  rviz_robotmodel_should_be_visible="PASS"
fi

host_visual_core_v2="FAIL"
root_cause="Official tb3_simulation_launch host visual v2 did not reach a valid visual core."
if [ "${ros2_launch_segfault}" = "YES" ]; then
  root_cause="ros2 launch segfaulted before ROS graph startup completed."
elif [ "${ros_log_dir_error}" = "YES" ]; then
  root_cause="ros2 launch could not create the real HOME .ros/log directory in this execution shell; run from the host GUI terminal where HOME is writable."
elif [ "${gzserver_exit_255}" = "YES" ]; then
  root_cause="gzserver exited with code 255."
elif [ "${turtlebot_spawned}" = "FAIL" ]; then
  root_cause="TurtleBot3 did not spawn, so TF and RobotModel cannot become valid."
elif [ "${gzserver_alive}" = "PASS" ] && [ "${gzclient_alive}" = "PASS" ] && [ "${turtlebot_spawned}" = "PASS" ] && [ "${robot_description_topic}" = "PASS" ] && [ "${joint_states_topic}" = "PASS" ] && [ "${scan_topic}" = "PASS" ] && [ "${odom_topic}" = "PASS" ] && [ "${tf_map_base}" = "PASS" ] && [ "${map_topic}" = "PASS" ] && [ "${nav2_lifecycle_active}" = "PASS" ] && [ "${navigate_to_pose_action}" = "PASS" ]; then
  host_visual_core_v2="PASS"
  root_cause="Gazebo, TurtleBot3, TF, SLAM, Nav2 lifecycle, and navigate_to_pose are ready."
elif [ "${gzserver_alive}" = "PASS" ] && [ "${turtlebot_spawned}" = "PASS" ] && [ "${tf_map_base}" = "PASS" ]; then
  host_visual_core_v2="PARTIAL"
  root_cause="Gazebo/TB3/TF are up, but Nav2 lifecycle or action is not fully ready."
fi

cat >"${SUMMARY}" <<EOF
# TB3 Host Visual v2 Summary

Generated: $(date -Is)
run_id=${RUN_ID}
pid=${LAUNCH_PID}
launch_exit_code=${launch_exit_code}

env_preserves_real_HOME=${env_preserves_real_HOME}
fastdds_udp_only_enabled=${fastdds_udp_only_enabled}
launch_pid_alive=${launch_pid_alive}
ros2_launch_segfault=${ros2_launch_segfault}
ros_log_dir_error=${ros_log_dir_error}
gzserver_alive=${gzserver_alive}
gzclient_alive=${gzclient_alive}
gzserver_exit_255=${gzserver_exit_255}
gazebo_node=${gazebo_node}
spawn_entity_service=${spawn_entity_service}
turtlebot_spawned=${turtlebot_spawned}
robot_state_publisher=${robot_state_publisher}
robot_description_topic=${robot_description_topic}
joint_states_topic=${joint_states_topic}
turtlebot3_diff_drive=${turtlebot3_diff_drive}
turtlebot3_laserscan=${turtlebot3_laserscan}
scan_topic=${scan_topic}
odom_topic=${odom_topic}
tf_topic=${tf_topic}
tf_static_topic=${tf_static_topic}
clock_topic=${clock_topic}
map_topic=${map_topic}
slam_toolbox_node=${slam_toolbox_node}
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
host_visual_core_v2=${host_visual_core_v2}
root_cause=${root_cause}
EOF

cat >"${REPORT}" <<EOF
# H3 TB3 Host Visual v2 Startup

Generated: $(date -Is)

$(cat "${SUMMARY}")

log=${LOG}
pid_file=${PID_FILE}
show_args=${SHOW_ARGS}
EOF

cat "${SUMMARY}"
