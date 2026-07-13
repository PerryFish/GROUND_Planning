#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LOG_DIR="${ROOT}/test-log/latest"
LOG_FILE="${LOG_DIR}/m_explore.log"
PID_FILE="${LOG_DIR}/m_explore.pid"
PARAM_FILE="${ROOT}/config/explore_lite_ground_v4.yaml"
EXTRA_LAUNCH_ARGS=()
EXTRA_RUN_ARGS=()
export GROUND_EXPLORE_CLEAN_GAZEBO_PATH=1
if [ "${GROUND_EXPLORE_DEBUG_LOG:-1}" = "1" ]; then
  EXTRA_LAUNCH_ARGS+=(--ros-args --log-level debug)
  EXTRA_RUN_ARGS+=(--log-level debug)
fi

mkdir -p "${LOG_DIR}"
# shellcheck disable=SC1091
source "${ROOT}/scripts/env_ground_explore.sh" >>"${LOG_FILE}" 2>&1

wait_for_topic() {
  local topic="$1"
  local waited=0
  while [ "${waited}" -le 120 ]; do
    if timeout 4 ros2 topic list 2>>"${LOG_FILE}" | grep -Fxq "${topic}"; then
      echo "topic ${topic}=FOUND" | tee -a "${LOG_FILE}"
      return 0
    fi
    echo "waiting topic ${topic}: ${waited}s" | tee -a "${LOG_FILE}"
    sleep 5
    waited=$((waited + 5))
  done
  echo "topic ${topic}=MISSING_AFTER_120S" | tee -a "${LOG_FILE}"
  return 1
}

wait_for_action() {
  local action="$1"
  local waited=0
  while [ "${waited}" -le 120 ]; do
    if timeout 4 ros2 action list 2>>"${LOG_FILE}" | grep -Fxq "${action}"; then
      echo "action ${action}=FOUND" | tee -a "${LOG_FILE}"
      return 0
    fi
    echo "waiting action ${action}: ${waited}s" | tee -a "${LOG_FILE}"
    sleep 5
    waited=$((waited + 5))
  done
  echo "action ${action}=MISSING_AFTER_120S" | tee -a "${LOG_FILE}"
  timeout 8 ros2 action list >>"${LOG_FILE}" 2>&1 || true
  timeout 8 ros2 node list >>"${LOG_FILE}" 2>&1 || true
  return 1
}

{
  echo "# run_m_explore"
  date
} >>"${LOG_FILE}"

if ! timeout 8 ros2 pkg prefix explore_lite >>"${LOG_FILE}" 2>&1; then
  echo "ERROR: explore_lite package is not visible. Rebuild/source ${ROOT}/ros2_ws first." | tee -a "${LOG_FILE}"
  exit 0
fi

for t in /map /tf /tf_static /scan /odom; do
  wait_for_topic "${t}" || true
done
wait_for_action /navigate_to_pose || true

for n in /controller_server /planner_server /bt_navigator /behavior_server /waypoint_follower /lifecycle_manager_navigation; do
  echo "lifecycle ${n}:" >>"${LOG_FILE}"
  timeout 6 ros2 lifecycle get "${n}" >>"${LOG_FILE}" 2>&1 || true
done

if [ -f "${PARAM_FILE}" ]; then
  echo "command=ros2 run explore_lite explore --ros-args --params-file ${PARAM_FILE} ${EXTRA_RUN_ARGS[*]:-}" >>"${LOG_FILE}"
  (ros2 run explore_lite explore --ros-args --params-file "${PARAM_FILE}" "${EXTRA_RUN_ARGS[@]}" >>"${LOG_FILE}" 2>&1) &
elif timeout 8 ros2 launch explore_lite explore.launch.py --show-args >>"${LOG_FILE}" 2>&1; then
  echo "command=ros2 launch explore_lite explore.launch.py ${EXTRA_LAUNCH_ARGS[*]:-}" >>"${LOG_FILE}"
  (ros2 launch explore_lite explore.launch.py "${EXTRA_LAUNCH_ARGS[@]}" >>"${LOG_FILE}" 2>&1) &
else
  PARAM_FILE="${ROOT}/ros2_ws/src/m-explore-ros2/explore/config/params.yaml"
  echo "launch unavailable, fallback to ros2 run explore_lite explore --ros-args --params-file ${PARAM_FILE} ${EXTRA_RUN_ARGS[*]:-}" >>"${LOG_FILE}"
  (ros2 run explore_lite explore --ros-args --params-file "${PARAM_FILE}" "${EXTRA_RUN_ARGS[@]}" >>"${LOG_FILE}" 2>&1) &
fi

pid=$!
echo "${pid}" >"${PID_FILE}"
echo "m_explore_pid=${pid}"
echo "m_explore_pid=${pid}" >>"${LOG_FILE}"
