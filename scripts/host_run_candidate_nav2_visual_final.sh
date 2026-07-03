#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
RUN_ID="$(date +%Y%m%d_%H%M%S)_host_candidate_nav2_visual_final"
RUN_DIR="${ROOT}/test-log/${RUN_ID}"
LATEST="${ROOT}/test-log/latest"
LOG="${LATEST}/host_candidate_nav2_visual_final.log"
SUMMARY="${LATEST}/host_candidate_nav2_visual_final_summary.md"
RVIZ_CFG="${ROOT}/rviz/ground_explore_v4_visual.rviz"

mkdir -p "${RUN_DIR}" "${ROOT}/reports"
rm -f "${LATEST}"
ln -s "${RUN_DIR}" "${LATEST}"
mkdir -p "${LATEST}/ros-log"

# shellcheck disable=SC1091
source "${ROOT}/scripts/env_ground_explore_host_final.sh" >"${LATEST}/host_candidate_env.log" 2>&1 || true
export ROS_LOG_DIR="${LATEST}/ros-log"

summary_get() {
  local key="$1"
  grep -h "^${key}=" "${LATEST}/host_ros_graph_snapshot_final.md" 2>/dev/null | tail -1 | cut -d= -f2-
}

write_summary() {
  local result="$1"
  local next="$2"
  local cause="$3"
  local launch_pid_alive gzserver_exit_255 spawn_entity_error gazebo_open_likely rviz_open_likely
  launch_pid_alive=FAIL
  if [ -r "${LATEST}/host_candidate_nav2_visual_final.pid" ]; then
    pid="$(cat "${LATEST}/host_candidate_nav2_visual_final.pid" 2>/dev/null || true)"
    [ -n "${pid}" ] && kill -0 "${pid}" >/dev/null 2>&1 && launch_pid_alive=PASS
  fi
  gazebo_open_likely="$(pgrep -x gzserver >/dev/null 2>&1 && echo YES || echo NO)"
  rviz_open_likely="$(pgrep -x rviz2 >/dev/null 2>&1 && echo YES || echo NO)"
  gzserver_exit_255=NO
  grep -qiE "gzserver.*died|exit code 255|process has died.*255" "${LATEST}"/*.log 2>/dev/null && gzserver_exit_255=YES
  spawn_entity_error=NO
  grep -qiE "spawn_entity.*(fail|error|unavailable)|Service /spawn_entity unavailable|Waiting for service /spawn_entity" "${LATEST}"/*.log 2>/dev/null && spawn_entity_error=YES

  cat >"${SUMMARY}" <<EOF
# Host Candidate Nav2 Visual Final Summary

Generated: $(date -Is)
run_id=${RUN_ID}

launch_pid_alive=${launch_pid_alive}
gazebo_open_likely=${gazebo_open_likely}
rviz_open_likely=${rviz_open_likely}
gzserver_exit_255=${gzserver_exit_255}
spawn_entity_error=${spawn_entity_error}
robot_description_topic=$(summary_get robot_description_topic || echo FAIL)
joint_states_topic=$(summary_get joint_states_topic || echo FAIL)
scan_topic=$(summary_get scan_topic || echo FAIL)
odom_topic=$(summary_get odom_topic || echo FAIL)
tf_map_base=$(summary_get tf_map_base || echo FAIL)
nav2_lifecycle_active=$(summary_get nav2_lifecycle_active || echo FAIL)
navigate_to_pose_action=$(summary_get navigate_to_pose_action || echo FAIL)
host_candidate_nav2_visual_final=${result}
recommended_next_step=${next}
root_cause=${cause}
EOF
  cat "${SUMMARY}"
}

ready_for_manual_goal() {
  [ "$(summary_get gzserver_alive)" = "PASS" ] &&
  { [ "$(summary_get gazebo_node)" = "PASS" ] || [ "$(summary_get spawn_entity_service)" = "PASS" ] || [ "$(summary_get turtlebot_spawned_by_topics)" = "PASS" ]; } &&
  [ "$(summary_get robot_description_topic)" = "PASS" ] &&
  [ "$(summary_get joint_states_topic)" = "PASS" ] &&
  [ "$(summary_get scan_topic)" = "PASS" ] &&
  [ "$(summary_get odom_topic)" = "PASS" ] &&
  [ "$(summary_get tf_odom_base_footprint)" = "PASS" ] &&
  [ "$(summary_get tf_base_footprint_base_link)" = "PASS" ] &&
  [ "$(summary_get map_topic)" = "PASS" ] &&
  [ "$(summary_get tf_map_base)" = "PASS" ] &&
  [ "$(summary_get nav2_lifecycle_active)" = "PASS" ] &&
  [ "$(summary_get navigate_to_pose_action)" = "PASS" ]
}

pkill -f "tb3_simulation_launch.py" || true
pkill -f "spawn_entity.py" || true
pkill -x "gzserver" || true
pkill -x "gzclient" || true
pkill -x "rviz2" || true
sleep 2

ros2 launch nav2_bringup tb3_simulation_launch.py slam:=True headless:=False use_rviz:=True \
  >"${LOG}" 2>&1 &
echo "$!" >"${LATEST}/host_candidate_nav2_visual_final.pid"

passed=NO
for _ in $(seq 1 24); do
  sleep 5
  bash "${ROOT}/scripts/snapshot_host_ros_graph_final.sh" >"${LATEST}/host_candidate_snapshot_last.log" 2>&1 || true
  if ready_for_manual_goal; then
    passed=YES
    break
  fi
done

if [ "${passed}" = "NO" ]; then
  echo "Primary use_rviz:=True launch did not reach full graph; trying use_rviz:=False plus separate RViz." >>"${LOG}"
  pkill -f "tb3_simulation_launch.py" || true
  pkill -f "spawn_entity.py" || true
  pkill -x "gzserver" || true
  pkill -x "gzclient" || true
  pkill -x "rviz2" || true
  sleep 3
  ros2 launch nav2_bringup tb3_simulation_launch.py slam:=True headless:=False use_rviz:=False \
    >"${LATEST}/host_candidate_nav2_visual_final_no_rviz.log" 2>&1 &
  echo "$!" >"${LATEST}/host_candidate_nav2_visual_final.pid"
  if [ -r "${RVIZ_CFG}" ]; then
    rviz2 -d "${RVIZ_CFG}" >"${LATEST}/host_candidate_rviz_separate.log" 2>&1 &
    echo "$!" >"${LATEST}/host_candidate_rviz_separate.pid"
  fi
  for _ in $(seq 1 24); do
    sleep 5
    bash "${ROOT}/scripts/snapshot_host_ros_graph_final.sh" >"${LATEST}/host_candidate_snapshot_last.log" 2>&1 || true
    if ready_for_manual_goal; then
      passed=YES
      break
    fi
  done
fi

if [ "${passed}" = "YES" ]; then
  write_summary PASS RUN_MANUAL_GOAL "Official visual launch produced TB3, scan, odom, map TF, active Nav2, and NavigateToPose."
else
  if grep -qiE "exit code 255|Service /spawn_entity unavailable|spawn_entity.*unavailable" "${LATEST}"/*.log 2>/dev/null; then
    write_summary FAIL RUN_SPLIT_FALLBACK "Official launch opened partially but spawn/Gazebo factory did not produce a complete ROS graph."
  else
    write_summary FAIL RUN_SPLIT_FALLBACK "Official launch did not reach scan/odom/map/Nav2 readiness within the timeout."
  fi
fi
