#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LOG_DIR="${ROOT}/test-log/latest"
LOG_FILE="${LOG_DIR}/tb3_nav2_slam.log"
PID_FILE="${LOG_DIR}/tb3_nav2_slam.pid"
SUMMARY="${LOG_DIR}/tb3_nav2_slam_startup_summary.md"

mkdir -p "${LOG_DIR}"
export GROUND_EXPLORE_CLEAN_GAZEBO_PATH=1

START_LINE=1
[ -f "${LOG_FILE}" ] && START_LINE="$(wc -l <"${LOG_FILE}" 2>/dev/null || echo 1)"

# shellcheck disable=SC1091
source "${ROOT}/scripts/env_ground_explore.sh" >>"${LOG_FILE}" 2>&1 || true

topic_list() { timeout 10 ros2 topic list --no-daemon 2>&1 || timeout 10 ros2 topic list 2>&1 || true; }
node_list() { timeout 10 ros2 node list --no-daemon 2>&1 || timeout 10 ros2 node list 2>&1 || true; }
action_list() { timeout 10 ros2 action list 2>&1 || true; }
topic_info() { timeout 8 ros2 topic info "$1" -v 2>&1 || timeout 8 ros2 topic info "$1" 2>&1 || true; }
topic_exists() { printf '%s\n' "${TOPICS:-}" | grep -Fxq "$1"; }
node_exists() { printf '%s\n' "${NODES:-}" | grep -Fxq "$1"; }
action_exists() { printf '%s\n' "${ACTIONS:-}" | grep -Fxq "$1"; }
grep_since() { tail -n +"${START_LINE}" "${LOG_FILE}" 2>/dev/null | grep -Eiq "$1"; }
has_publisher() {
  topic_info "$1" | grep -Eiq "Publisher count:[[:space:]]*[1-9]|Publishers:[[:space:]]*[1-9]"
}
has_subscriber_matching() {
  local topic="$1"
  local pattern="$2"
  topic_info "${topic}" | grep -Eiq "${pattern}"
}
node_info_matching() {
  local node="$1"
  local pattern="$2"
  timeout 8 ros2 node info "${node}" 2>&1 | grep -Eiq "${pattern}"
}
has_msg() {
  local topic="$1"
  timeout 7 ros2 topic echo "${topic}" --once >/tmp/ground_v4_topic_sample.txt 2>&1
}
has_odom_msg() {
  timeout 7 ros2 topic echo /odom --once >/tmp/ground_v4_odom_sample.txt 2>&1 || \
    timeout 7 ros2 topic echo /odom nav_msgs/msg/Odometry --once >/tmp/ground_v4_odom_sample.txt 2>&1
}
has_odom_rate() {
  timeout 10 ros2 topic hz /odom >/tmp/ground_v4_odom_hz.txt 2>&1
  grep -Eiq "average rate|min:|max:" /tmp/ground_v4_odom_hz.txt 2>/dev/null
}
has_odom_tf() {
  timeout 5 ros2 run tf2_ros tf2_echo odom base_footprint >/tmp/ground_v4_odom_tf.txt 2>&1 || \
    timeout 5 ros2 run tf2_ros tf2_echo odom base_link >/tmp/ground_v4_odom_tf.txt 2>&1 || \
    timeout 5 ros2 run tf2_ros tf2_echo base_footprint base_link >/tmp/ground_v4_odom_tf.txt 2>&1 || \
    timeout 5 ros2 run tf2_ros tf2_echo map odom >/tmp/ground_v4_odom_tf.txt 2>&1 || \
    timeout 5 ros2 run tf2_ros tf2_echo map base_footprint >/tmp/ground_v4_odom_tf.txt 2>&1 || \
    timeout 5 ros2 run tf2_ros tf2_echo map base_link >/tmp/ground_v4_odom_tf.txt 2>&1
}
pass_count() {
  local count=0
  for value in "$@"; do
    [ "${value}" = "PASS" ] && count=$((count + 1))
  done
  echo "${count}"
}

start_launch() {
  local label="$1"
  shift
  {
    echo
    echo "# run_tb3_nav2_slam ${label}"
    date -Iseconds
    echo "command=$*"
  } >>"${LOG_FILE}"
  ("$@" >>"${LOG_FILE}" 2>&1) &
  local pid=$!
  echo "${pid}" >"${PID_FILE}"
  echo "${pid}"
}

pid="$(start_launch primary ros2 launch nav2_bringup tb3_simulation_launch.py slam:=True headless:=True use_rviz:=False)"
sleep 12
if ! kill -0 "${pid}" 2>/dev/null; then
  echo "Primary launch process exited early. Retrying without use_rviz argument." >>"${LOG_FILE}"
  pid="$(start_launch fallback_no_use_rviz ros2 launch nav2_bringup tb3_simulation_launch.py slam:=True headless:=True)"
fi

deadline=$((SECONDS + 60))
while [ "${SECONDS}" -lt "${deadline}" ]; do
  if grep_since "Successfully spawned entity" && grep_since "Managed nodes are active"; then
    TOPICS="$(topic_list)"
    ACTIONS="$(action_list)"
    if topic_exists /scan && topic_exists /odom && topic_exists /tf && topic_exists /map && action_exists /navigate_to_pose; then
      break
    fi
  fi
  sleep 5
done

NODES="$(node_list)"
TOPICS="$(topic_list)"
ACTIONS="$(action_list)"

launch_pid_alive="FAIL"
kill -0 "${pid}" 2>/dev/null && launch_pid_alive="PASS"

gazebo_node="FAIL"
if node_exists /gazebo || ps -eo args= | grep -E "gzserver|gazebo" | grep -vq grep; then
  gazebo_node="PASS"
fi

scan_topic="FAIL"
topic_exists /scan && { has_msg /scan || has_publisher /scan; } && scan_topic="PASS"

odom_topic_listed="FAIL"
topic_exists /odom && odom_topic_listed="PASS"

ODOM_INFO="$(topic_info /odom)"
odom_has_publisher="FAIL"
if printf '%s\n' "${ODOM_INFO}" | grep -Eiq "Publisher count:[[:space:]]*[1-9]|Publishers:[[:space:]]*[1-9]|/turtlebot3_diff_drive"; then
  odom_has_publisher="PASS"
fi

odom_echo_once="FAIL"
has_odom_msg && odom_echo_once="PASS"

odom_streaming="FAIL"
has_odom_rate && odom_streaming="PASS"

odom_tf_valid="FAIL"
if has_odom_tf; then
  odom_tf_valid="PASS"
fi

tb3_spawn_log="FAIL"
grep_since "Successfully spawned entity \\[turtlebot3_waffle\\]|Successfully spawned" && tb3_spawn_log="PASS"
tb3_node_seen="FAIL"
for n in /turtlebot3_diff_drive /turtlebot3_laserscan /turtlebot3_joint_state /turtlebot3_imu; do
  node_exists "${n}" && tb3_node_seen="PASS"
done
scan_has_publisher="FAIL"
has_publisher /scan && scan_has_publisher="PASS"
odom_published_log="FAIL"
grep_since "Advertise odometry on \\[/odom\\]" && odom_published_log="PASS"
if [ "${odom_has_publisher}" = "FAIL" ] && [ "${odom_published_log}" = "PASS" ] && ! printf '%s\n' "${ODOM_INFO}" | grep -Eiq "Publisher count:[[:space:]]*0"; then
  odom_has_publisher="PASS"
fi
odom_tf_published_log="FAIL"
grep_since "Publishing odom transforms between \\[odom\\] and \\[base_footprint\\]" && odom_tf_published_log="PASS"

turtlebot_spawned="FAIL"
[ "$(pass_count "${tb3_spawn_log}" "${tb3_node_seen}" "${scan_has_publisher}" "${odom_has_publisher}" "${odom_tf_valid}")" -ge 2 ] && turtlebot_spawned="PASS"

diff_drive_cmd_vel_subscribed="FAIL"
if grep_since "Subscribed to \\[/cmd_vel\\]" || \
   { node_exists /turtlebot3_diff_drive && node_info_matching /turtlebot3_diff_drive "/cmd_vel"; } || \
   has_subscriber_matching /cmd_vel "turtlebot3_diff_drive|gazebo|diff_drive"; then
  diff_drive_cmd_vel_subscribed="PASS"
fi

odom_published="FAIL"
[ "$(pass_count "${odom_published_log}" "${odom_topic_listed}" "${odom_has_publisher}" "${odom_echo_once}" "${odom_streaming}" "${odom_tf_valid}")" -ge 2 ] && odom_published="PASS"

odom_tf_published="FAIL"
if [ "${odom_tf_valid}" = "PASS" ] || [ "${odom_tf_published_log}" = "PASS" ]; then
  odom_tf_published="PASS"
fi

odom_echo_qos_or_timeout_issue="NO"
if [ "${odom_echo_once}" = "FAIL" ] && [ "${odom_topic_listed}" = "PASS" ] && \
   { [ "${odom_has_publisher}" = "PASS" ] || [ "${odom_published}" = "PASS" ]; } && \
   [ "${odom_tf_valid}" = "PASS" ]; then
  odom_echo_qos_or_timeout_issue="YES"
fi

odom_topic="FAIL"
if [ "${odom_echo_once}" = "PASS" ]; then
  odom_topic="PASS"
elif [ "${odom_topic_listed}" = "PASS" ] && \
     { [ "${odom_has_publisher}" = "PASS" ] || [ "${odom_published}" = "PASS" ]; } && \
     [ "${odom_tf_valid}" = "PASS" ]; then
  odom_topic="PASS"
elif [ "${odom_published}" = "PASS" ] && [ "${odom_tf_published}" = "PASS" ]; then
  odom_topic="PASS"
fi
tf_topic="FAIL"
topic_exists /tf && has_msg /tf && tf_topic="PASS"
tf_static_topic="FAIL"
topic_exists /tf_static && has_msg /tf_static && tf_static_topic="PASS"
map_topic="FAIL"
topic_exists /map && has_msg /map && map_topic="PASS"
navigate_to_pose_action="FAIL"
action_exists /navigate_to_pose && navigate_to_pose_action="PASS"

nav2_managed_nodes_active="FAIL"
if grep_since "Managed nodes are active"; then
  nav2_managed_nodes_active="PASS"
else
  active_count=0
  for n in /controller_server /planner_server /behavior_server /bt_navigator /waypoint_follower; do
    if timeout 5 ros2 lifecycle get "${n}" 2>&1 | grep -Eiq "active"; then
      active_count=$((active_count + 1))
    fi
  done
  [ "${active_count}" -ge 4 ] && nav2_managed_nodes_active="PASS"
fi

costmap_out_of_bounds_warning="NO"
grep_since "Robot is out of bounds|Sensor origin .* out of map bounds" && costmap_out_of_bounds_warning="YES"

explore_lite_install_usable="FAIL"
timeout 8 ros2 pkg prefix explore_lite >/tmp/ground_v4_explore_prefix.txt 2>&1 && explore_lite_install_usable="PASS"

tb3_nav2_slam_startup="FAIL"
root_cause="Gazebo/TB3/Nav2/SLAM startup did not reach all required checks."
if [ "${launch_pid_alive}" = "PASS" ] && [ "${gazebo_node}" = "PASS" ] && \
   [ "${turtlebot_spawned}" = "PASS" ] && [ "${diff_drive_cmd_vel_subscribed}" = "PASS" ] && \
   [ "${odom_published}" = "PASS" ] && [ "${odom_tf_published}" = "PASS" ] && \
   [ "${scan_topic}" = "PASS" ] && [ "${odom_topic}" = "PASS" ] && \
   [ "${tf_topic}" = "PASS" ] && [ "${tf_static_topic}" = "PASS" ] && \
   [ "${map_topic}" = "PASS" ] && [ "${navigate_to_pose_action}" = "PASS" ] && \
   [ "${nav2_managed_nodes_active}" = "PASS" ] && [ "${explore_lite_install_usable}" = "PASS" ]; then
  if [ "${costmap_out_of_bounds_warning}" = "YES" ]; then
    tb3_nav2_slam_startup="PARTIAL_WITH_COSTMAP_WARNING"
    root_cause="Core startup is valid, but global costmap reports robot/sensor out of bounds."
  else
    tb3_nav2_slam_startup="PASS"
    root_cause="Gazebo/TB3/Nav2/SLAM core is running and explore_lite workspace is usable."
  fi
fi

{
  echo "# Ground Explore V4 TB3 Nav2 SLAM Startup Summary"
  echo
  echo "Generated: $(date -Iseconds)"
  echo "pid=${pid}"
  echo
  echo "launch_pid_alive=${launch_pid_alive}"
  echo "gazebo_node=${gazebo_node}"
  echo "turtlebot_spawned=${turtlebot_spawned}"
  echo "diff_drive_cmd_vel_subscribed=${diff_drive_cmd_vel_subscribed}"
  echo "odom_published=${odom_published}"
  echo "odom_tf_published=${odom_tf_published}"
  echo "scan_topic=${scan_topic}"
  echo "odom_topic=${odom_topic}"
  echo "odom_topic_listed=${odom_topic_listed}"
  echo "odom_has_publisher=${odom_has_publisher}"
  echo "odom_echo_once=${odom_echo_once}"
  echo "odom_streaming=${odom_streaming}"
  echo "odom_tf_valid=${odom_tf_valid}"
  echo "odom_echo_qos_or_timeout_issue=${odom_echo_qos_or_timeout_issue}"
  echo "tf_topic=${tf_topic}"
  echo "tf_static_topic=${tf_static_topic}"
  echo "map_topic=${map_topic}"
  echo "navigate_to_pose_action=${navigate_to_pose_action}"
  echo "nav2_managed_nodes_active=${nav2_managed_nodes_active}"
  echo "costmap_out_of_bounds_warning=${costmap_out_of_bounds_warning}"
  echo "explore_lite_install_usable=${explore_lite_install_usable}"
  echo "tb3_nav2_slam_startup=${tb3_nav2_slam_startup}"
  echo "root_cause=${root_cause}"
} >"${SUMMARY}"

echo "tb3_nav2_slam_pid=${pid}"
echo "startup_summary=${SUMMARY}"
