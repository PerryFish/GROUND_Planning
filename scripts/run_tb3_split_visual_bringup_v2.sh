#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
RUN_ID="$(date +%Y%m%d_%H%M%S)_split_visual_v2"
RUN_DIR="${ROOT}/test-log/${RUN_ID}"
LATEST="${ROOT}/test-log/latest"
SUMMARY="${LATEST}/tb3_split_visual_bringup_v2_summary.md"
REPORT="${ROOT}/reports/H4_split_visual_bringup_v2.md"
WORLD="/opt/ros/humble/share/nav2_bringup/worlds/world_only.model"
WAFFLE_MODEL="/opt/ros/humble/share/nav2_bringup/worlds/waffle.model"
NAV2_PARAMS="/opt/ros/humble/share/nav2_bringup/params/nav2_params.yaml"

mkdir -p "${RUN_DIR}" "${ROOT}/reports"
rm -f "${LATEST}"
ln -s "${RUN_DIR}" "${LATEST}"

# shellcheck disable=SC1091
source "${ROOT}/scripts/env_ground_explore_host_visual_v2.sh" >"${LATEST}/split_visual_v2_env.log" 2>&1 || true

pkill -f "tb3_simulation_launch.py" || true
pkill -f "spawn_entity.py" || true
pkill -x "gzserver" || true
pkill -x "gzclient" || true
pkill -f "/usr/bin/gazebo" || true
pkill -f "gazebo --verbose" || true
sleep 2

gazebo --verbose -s libgazebo_ros_init.so -s libgazebo_ros_factory.so "${WORLD}" >"${LATEST}/split_gazebo.log" 2>&1 &
GAZEBO_PID=$!
echo "${GAZEBO_PID}" >"${LATEST}/split_gazebo.pid"

service_exists() { timeout 5 ros2 service list 2>/dev/null | grep -Fxq "$1"; }
node_exists() { timeout 5 ros2 node list 2>/dev/null | grep -Fxq "$1"; }
topic_exists() { timeout 5 ros2 topic list 2>/dev/null | grep -Fxq "$1"; }
action_exists() { timeout 5 ros2 action list 2>/dev/null | grep -Fxq "$1"; }
lifecycle_active() { timeout 5 ros2 lifecycle get "$1" 2>/dev/null | grep -qi "active"; }
tf_ok() { timeout 6 ros2 run tf2_ros tf2_echo "$1" "$2" >/tmp/ground_explore_h4_tf.$$ 2>&1 && grep -q "Translation:" /tmp/ground_explore_h4_tf.$$; }

for _ in $(seq 1 12); do
  service_exists "/spawn_entity" && break
  sleep 5
done

ros2 launch turtlebot3_gazebo robot_state_publisher.launch.py use_sim_time:=True >"${LATEST}/split_robot_state_publisher.log" 2>&1 &
RSP_PID=$!
echo "${RSP_PID}" >"${LATEST}/split_robot_state_publisher.pid"
sleep 5

if service_exists "/spawn_entity"; then
  timeout 45 ros2 run gazebo_ros spawn_entity.py -entity turtlebot3_waffle -file "${WAFFLE_MODEL}" -x 0.0 -y 0.0 -z 0.01 >"${LATEST}/split_spawn_entity.log" 2>&1 || true
else
  echo "spawn_entity service missing" >"${LATEST}/split_spawn_entity.log"
fi

for _ in $(seq 1 12); do
  if topic_exists "/scan" && topic_exists "/odom" && topic_exists "/joint_states" && topic_exists "/tf" && topic_exists "/tf_static"; then
    break
  fi
  sleep 5
done

ros2 launch slam_toolbox online_async_launch.py use_sim_time:=True >"${LATEST}/split_slam_toolbox.log" 2>&1 &
SLAM_PID=$!
echo "${SLAM_PID}" >"${LATEST}/split_slam_toolbox.pid"
for _ in $(seq 1 12); do
  topic_exists "/map" && break
  sleep 5
done

ros2 launch nav2_bringup navigation_launch.py use_sim_time:=True autostart:=True params_file:="${NAV2_PARAMS}" >"${LATEST}/split_nav2.log" 2>&1 &
NAV2_PID=$!
echo "${NAV2_PID}" >"${LATEST}/split_nav2.pid"
for _ in $(seq 1 18); do
  if lifecycle_active "/controller_server" && lifecycle_active "/planner_server" && lifecycle_active "/bt_navigator" && action_exists "/navigate_to_pose"; then
    break
  fi
  sleep 5
done

gazebo_world="$(pgrep -af "gzserver" >/dev/null 2>&1 && echo PASS || echo FAIL)"
spawn_entity_service="$(service_exists "/spawn_entity" && echo PASS || echo FAIL)"
robot_state_publisher="$(node_exists "/robot_state_publisher" && echo PASS || echo FAIL)"
scan_topic="$(topic_exists "/scan" && echo PASS || echo FAIL)"
odom_topic="$(topic_exists "/odom" && echo PASS || echo FAIL)"
joint_states_topic="$(topic_exists "/joint_states" && echo PASS || echo FAIL)"
tf_map_base="$(tf_ok map base_footprint && echo PASS || echo FAIL)"
slam_toolbox="$(node_exists "/slam_toolbox" && echo PASS || echo FAIL)"
map_topic="$(topic_exists "/map" && echo PASS || echo FAIL)"
nav2_bringup="FAIL"
if node_exists "/controller_server" && node_exists "/planner_server" && node_exists "/bt_navigator"; then nav2_bringup="PASS"; fi
nav2_lifecycle_active="FAIL"
if lifecycle_active "/controller_server" && lifecycle_active "/planner_server" && lifecycle_active "/bt_navigator"; then nav2_lifecycle_active="PASS"; fi
navigate_to_pose_action="$(action_exists "/navigate_to_pose" && echo PASS || echo FAIL)"

turtlebot_spawned="FAIL"
if grep -q "Successfully spawned entity" "${LATEST}/split_spawn_entity.log" 2>/dev/null || { [ "${scan_topic}" = "PASS" ] && [ "${odom_topic}" = "PASS" ]; }; then
  turtlebot_spawned="PASS"
fi

split_visual_core_v2="FAIL"
root_cause="Split bringup did not reach Gazebo/TB3/SLAM/Nav2 readiness."
if [ "${gazebo_world}" = "PASS" ] && [ "${turtlebot_spawned}" = "PASS" ] && [ "${scan_topic}" = "PASS" ] && [ "${odom_topic}" = "PASS" ] && [ "${joint_states_topic}" = "PASS" ] && [ "${tf_map_base}" = "PASS" ] && [ "${map_topic}" = "PASS" ] && [ "${nav2_lifecycle_active}" = "PASS" ] && [ "${navigate_to_pose_action}" = "PASS" ]; then
  split_visual_core_v2="PASS"
  root_cause="Split visual bringup reached Gazebo/TB3/SLAM/Nav2 readiness."
elif [ "${gazebo_world}" = "PASS" ] && [ "${turtlebot_spawned}" = "PASS" ] && [ "${scan_topic}" = "PASS" ] && [ "${odom_topic}" = "PASS" ]; then
  split_visual_core_v2="PARTIAL"
  root_cause="Split Gazebo/TB3 is up, but SLAM/Nav2/TF is incomplete."
fi

cat >"${SUMMARY}" <<EOF
# TB3 Split Visual Bringup v2 Summary

Generated: $(date -Is)

gazebo_world=${gazebo_world}
spawn_entity_service=${spawn_entity_service}
robot_state_publisher=${robot_state_publisher}
turtlebot_spawned=${turtlebot_spawned}
scan_topic=${scan_topic}
odom_topic=${odom_topic}
joint_states_topic=${joint_states_topic}
tf_map_base=${tf_map_base}
slam_toolbox=${slam_toolbox}
map_topic=${map_topic}
nav2_bringup=${nav2_bringup}
nav2_lifecycle_active=${nav2_lifecycle_active}
navigate_to_pose_action=${navigate_to_pose_action}
split_visual_core_v2=${split_visual_core_v2}
root_cause=${root_cause}
EOF

cat >"${REPORT}" <<EOF
# H4 Split Visual Bringup v2

Generated: $(date -Is)

$(cat "${SUMMARY}")
EOF

cat "${SUMMARY}"
