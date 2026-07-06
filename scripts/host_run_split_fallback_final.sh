#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LATEST="${ROOT}/test-log/latest"
if [ -n "${GROUND_EXPLORE_RUN_DIR:-}" ]; then
  RUN_DIR="${GROUND_EXPLORE_RUN_DIR}"
  RUN_ID="$(basename "${RUN_DIR}")"
else
  RUN_ID="$(date +%Y%m%d_%H%M%S)_host_split_fallback_final"
  RUN_DIR="${ROOT}/test-log/${RUN_ID}"
fi
WORLD="/opt/ros/humble/share/nav2_bringup/worlds/world_only.model"
WAFFLE_MODEL="/opt/ros/humble/share/nav2_bringup/worlds/waffle.model"
RSP_LAUNCH="${ROOT}/launch/robot_state_publisher_tb3_waffle_v3.launch.py"
NAV2_PARAMS="/opt/ros/humble/share/nav2_bringup/params/nav2_params.yaml"
SUMMARY="${LATEST}/host_split_fallback_final_summary.md"

mkdir -p "${RUN_DIR}" "${ROOT}/reports"
rm -f "${LATEST}"
ln -s "${RUN_DIR}" "${LATEST}"
mkdir -p "${LATEST}/ros-log"
SUMMARY="${LATEST}/host_split_fallback_final_summary.md"

# shellcheck disable=SC1091
source "${ROOT}/scripts/env_ground_explore_host_final.sh" >"${LATEST}/host_split_env.log" 2>&1 || true
if [ "${HOME:-}" != "/home/nuaa" ]; then
  export HOME="/home/nuaa"
  echo "HOME corrected to ${HOME}" >>"${LATEST}/host_split_env.log"
fi
export ROS_LOG_DIR="${LATEST}/ros-log"

node_exists() { timeout 5 ros2 node list 2>/dev/null | grep -Fxq "$1"; }
topic_exists() { timeout 5 ros2 topic list 2>/dev/null | grep -Fxq "$1"; }
service_exists() { timeout 5 ros2 service list 2>/dev/null | grep -Fxq "$1"; }
action_exists() { timeout 5 ros2 action list 2>/dev/null | grep -Fxq "$1"; }
lifecycle_active() { timeout 5 ros2 lifecycle get "$1" 2>/dev/null | grep -qi "active"; }
tf_ok() {
  local parent="$1"
  local child="$2"
  timeout 6 ros2 run tf2_ros tf2_echo "${parent}" "${child}" >"${LATEST}/host_split_tf_${parent}_${child}.log" 2>&1 &&
    grep -q "Translation:" "${LATEST}/host_split_tf_${parent}_${child}.log"
}
wait_until() {
  local max_seconds="$1"
  local cmd="$2"
  local waited=0
  while [ "${waited}" -lt "${max_seconds}" ]; do
    if eval "${cmd}"; then
      return 0
    fi
    sleep 5
    waited=$((waited + 5))
  done
  return 1
}
write_summary() {
  local result="$1"
  local next="$2"
  local cause="$3"
  cat >"${SUMMARY}" <<EOF
# Host Split Fallback Final Summary

Generated: $(date -Is)
run_id=${RUN_ID}

env_real_home=${env_real_home}
port_11345_free=${port_11345_free}
port_11345_owner=${port_11345_owner}
split_stage_A_factory=${split_stage_A_factory}
spawn_entity_service=${spawn_entity_service}
split_stage_B_rsp=${split_stage_B_rsp}
robot_description_topic=${robot_description_topic}
split_stage_C_spawn=${split_stage_C_spawn}
scan_topic=${scan_topic}
odom_topic=${odom_topic}
joint_states_topic=${joint_states_topic}
tf_odom_base_footprint=${tf_odom_base_footprint}
split_stage_D_slam=${split_stage_D_slam}
map_topic=${map_topic}
tf_map_base=${tf_map_base}
split_stage_E_nav2=${split_stage_E_nav2}
nav2_lifecycle_active=${nav2_lifecycle_active}
navigate_to_pose_action=${navigate_to_pose_action}
host_split_fallback_final=${result}
recommended_next_step=${next}
root_cause=${cause}
EOF
  cat "${SUMMARY}"
}

split_stage_A_factory=FAIL
spawn_entity_service=FAIL
split_stage_B_rsp=FAIL
robot_description_topic=FAIL
split_stage_C_spawn=FAIL
scan_topic=FAIL
odom_topic=FAIL
joint_states_topic=FAIL
tf_odom_base_footprint=FAIL
split_stage_D_slam=FAIL
map_topic=FAIL
tf_map_base=FAIL
split_stage_E_nav2=FAIL
nav2_lifecycle_active=FAIL
navigate_to_pose_action=FAIL
env_real_home=FAIL
[ "${HOME:-}" = "/home/nuaa" ] && env_real_home=PASS
port_11345_free=UNKNOWN
port_11345_owner=NONE

if ss -ltnp 2>/dev/null | grep -q ':11345'; then
  GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/stop_ground_explore_host_processes.sh" >"${LATEST}/host_split_stop_before_stage_A.log" 2>&1 || true
fi
if ss -ltnp 2>/dev/null | grep -q ':11345'; then
  port_11345_free=FAIL
  port_11345_owner="$(ss -ltnp 2>/dev/null | grep ':11345' | sed -n '1,5p' | tr '\n' ';')"
  write_summary FAIL FIX_PORT_CONFLICT "Gazebo master port already in use by ${port_11345_owner}"
  exit 0
fi
port_11345_free=PASS

gzserver --verbose -s libgazebo_ros_init.so -s libgazebo_ros_factory.so "${WORLD}" \
  >"${LATEST}/host_split_stage_A_gzserver.log" 2>&1 &
echo "$!" >"${LATEST}/host_split_stage_A_gzserver.pid"
wait_until 60 'pgrep -x gzserver >/dev/null 2>&1 && service_exists /spawn_entity && topic_exists /clock' || true
spawn_entity_service="$(service_exists /spawn_entity && echo PASS || echo FAIL)"
if pgrep -x gzserver >/dev/null 2>&1 && [ "${spawn_entity_service}" = "PASS" ] && topic_exists /clock; then
  split_stage_A_factory=PASS
else
  write_summary FAIL FIX_STAGE_A "Gazebo factory did not expose /spawn_entity and /clock."
  exit 0
fi

gzclient --verbose >"${LATEST}/host_split_stage_A_gzclient_optional.log" 2>&1 &
echo "$!" >"${LATEST}/host_split_stage_A_gzclient_optional.pid"

ros2 launch "${RSP_LAUNCH}" >"${LATEST}/host_split_stage_B_rsp.log" 2>&1 &
echo "$!" >"${LATEST}/host_split_stage_B_rsp.pid"
wait_until 35 'node_exists /robot_state_publisher && topic_exists /robot_description && topic_exists /tf_static && tf_ok base_footprint base_link' || true
robot_description_topic="$(topic_exists /robot_description && echo PASS || echo FAIL)"
if node_exists /robot_state_publisher && [ "${robot_description_topic}" = "PASS" ] && tf_ok base_footprint base_link; then
  split_stage_B_rsp=PASS
else
  write_summary FAIL FIX_STAGE_C "robot_state_publisher did not publish robot_description and base fixed TF."
  exit 0
fi

timeout 60 ros2 run gazebo_ros spawn_entity.py -entity turtlebot3_waffle -file "${WAFFLE_MODEL}" -x -2.0 -y -0.5 -z 0.01 -Y 0.0 \
  >"${LATEST}/host_split_stage_C_spawn.log" 2>&1 || true
wait_until 75 'topic_exists /scan && topic_exists /odom && topic_exists /joint_states && topic_exists /tf && tf_ok odom base_footprint' || true
scan_topic="$(topic_exists /scan && echo PASS || echo FAIL)"
odom_topic="$(topic_exists /odom && echo PASS || echo FAIL)"
joint_states_topic="$(topic_exists /joint_states && echo PASS || echo FAIL)"
tf_odom_base_footprint="$(tf_ok odom base_footprint && echo PASS || echo FAIL)"
if { grep -q "Successfully spawned entity" "${LATEST}/host_split_stage_C_spawn.log" 2>/dev/null || [ "${scan_topic}" = "PASS" ]; } && [ "${odom_topic}" = "PASS" ] && [ "${tf_odom_base_footprint}" = "PASS" ]; then
  split_stage_C_spawn=PASS
else
  write_summary FAIL FIX_STAGE_C "TurtleBot3 spawn did not produce /scan, /odom, and odom to base TF."
  exit 0
fi

ros2 launch nav2_bringup slam_launch.py use_sim_time:=True params_file:="${NAV2_PARAMS}" \
  >"${LATEST}/host_split_stage_D_slam.log" 2>&1 &
echo "$!" >"${LATEST}/host_split_stage_D_slam.pid"
wait_until 90 'node_exists /slam_toolbox && topic_exists /map && tf_ok map odom && tf_ok map base_footprint' || true
map_topic="$(topic_exists /map && echo PASS || echo FAIL)"
tf_map_base="$(tf_ok map base_footprint && echo PASS || echo FAIL)"
if node_exists /slam_toolbox && [ "${map_topic}" = "PASS" ] && [ "${tf_map_base}" = "PASS" ]; then
  split_stage_D_slam=PASS
else
  write_summary FAIL FIX_STAGE_D "SLAM did not provide /map and map to base TF."
  exit 0
fi

ros2 launch nav2_bringup navigation_launch.py use_sim_time:=True autostart:=True params_file:="${NAV2_PARAMS}" use_composition:=False \
  >"${LATEST}/host_split_stage_E_nav2.log" 2>&1 &
echo "$!" >"${LATEST}/host_split_stage_E_nav2.pid"
wait_until 120 'node_exists /controller_server && node_exists /planner_server && node_exists /bt_navigator && lifecycle_active /controller_server && lifecycle_active /planner_server && lifecycle_active /bt_navigator && action_exists /navigate_to_pose' || true
if lifecycle_active /controller_server && lifecycle_active /planner_server && lifecycle_active /bt_navigator; then
  nav2_lifecycle_active=PASS
fi
navigate_to_pose_action="$(action_exists /navigate_to_pose && echo PASS || echo FAIL)"
if [ "${nav2_lifecycle_active}" = "PASS" ] && [ "${navigate_to_pose_action}" = "PASS" ]; then
  split_stage_E_nav2=PASS
  write_summary PASS RUN_MANUAL_GOAL "Split fallback reached Gazebo/TB3/SLAM/Nav2 readiness."
else
  write_summary FAIL FIX_STAGE_E "Nav2 did not become active or NavigateToPose is missing."
fi
