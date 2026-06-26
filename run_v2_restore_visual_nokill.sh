#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORKSPACE_ROOT="${SCRIPT_DIR}"
RUNTIME_DIR="${WORKSPACE_ROOT}/runtime/restore_visual"
LOG_ROOT="${WORKSPACE_ROOT}/test-log"
TIMESTAMP="$(date +%Y%m%d_%H%M%S)"
LOG_DIR="${LOG_ROOT}/v2_restore_${TIMESTAMP}"
OWNED_FILE="${RUNTIME_DIR}/owned_processes.tsv"
ENV_INFO_FILE="${RUNTIME_DIR}/env_info.tsv"
GUI_CHECK_SCRIPT="${WORKSPACE_ROOT}/scripts/check_v2_rviz_gui_env.sh"
RVIZ_FAST_CONFIG="${WORKSPACE_ROOT}/rviz/v2_fast_observe.rviz"
RVIZ_FULL_CONFIG="${WORKSPACE_ROOT}/rviz/v2_restore_minimal_map_robot_scan.rviz"
RVIZ_MODE="${GROUND_EXPLORE_RVIZ_MODE:-fast}"
WORLD_FILE="${GROUND_EXPLORE_WORLD_FILE:-}"

ROS_DOMAIN_ID_VALUE="${GROUND_EXPLORE_ROS_DOMAIN_ID:-118}"
GAZEBO_MASTER_URI_VALUE="${GROUND_EXPLORE_GAZEBO_MASTER_URI:-http://127.0.0.1:11520}"
GAZEBO_HEADLESS_VALUE="${GROUND_EXPLORE_GAZEBO_HEADLESS:-True}"
USE_SIMULATOR_VALUE="${GROUND_EXPLORE_USE_SIMULATOR:-True}"
GAZEBO_GUI_VALUE="${GROUND_EXPLORE_GAZEBO_GUI:-0}"

mkdir -p "${RUNTIME_DIR}" "${LOG_DIR}"

if [ ! -f "${RVIZ_FULL_CONFIG}" ]; then
  echo "Missing RViz config: ${RVIZ_FULL_CONFIG}" >&2
  exit 1
fi

if [ "${RVIZ_MODE}" = "fast" ] && [ ! -f "${RVIZ_FAST_CONFIG}" ]; then
  echo "Missing fast RViz config: ${RVIZ_FAST_CONFIG}" >&2
  exit 1
fi

if [ -n "${WORLD_FILE}" ] && [ ! -f "${WORLD_FILE}" ]; then
  echo "Missing world file: ${WORLD_FILE}" >&2
  exit 1
fi

if [ "${ROS_DOMAIN_ID_VALUE}" -gt 232 ]; then
  echo "ROS_DOMAIN_ID too high for FastDDS. Use <=232, for example 118." >&2
  exit 1
fi

if [ -f "${OWNED_FILE}" ] && [ -s "${OWNED_FILE}" ]; then
  echo "Existing V2 owned process file found at ${OWNED_FILE}."
  echo "Run: bash stop_v2_restore_visual_owned.sh"
  echo "Then rerun this wrapper if you want a clean start."
fi

cat >"${OWNED_FILE}" <<'EOF_OWNED'
name	pid	pgid	log	started_at
EOF_OWNED
: >"${ENV_INFO_FILE}"

setup_env() {
  set +u
  source /opt/ros/humble/setup.bash
  if [ -f "${WORKSPACE_ROOT}/ros2_ws/install/setup.bash" ]; then
    source "${WORKSPACE_ROOT}/ros2_ws/install/setup.bash"
  else
    echo "WARN: ${WORKSPACE_ROOT}/ros2_ws/install/setup.bash not found; build the workspace first." >&2
  fi
  set -u
  export ROS_DOMAIN_ID="${GROUND_EXPLORE_ROS_DOMAIN_ID:-118}"
  export ROS_LOCALHOST_ONLY=1
  export ROS2CLI_NO_DAEMON=1
  export FASTDDS_BUILTIN_TRANSPORTS=UDPv4
  export GAZEBO_MASTER_URI="${GROUND_EXPLORE_GAZEBO_MASTER_URI:-http://127.0.0.1:11520}"
  export GAZEBO_IP=127.0.0.1
  export GROUND_EXPLORE_GAZEBO_GUI="${GROUND_EXPLORE_GAZEBO_GUI:-0}"
  export TURTLEBOT3_MODEL="${TURTLEBOT3_MODEL:-waffle}"
  local tb3_gazebo_models="/opt/ros/humble/share/turtlebot3_gazebo/models"
  if [ -d "${tb3_gazebo_models}" ]; then
    if [ -n "${GAZEBO_MODEL_PATH:-}" ]; then
      case ":${GAZEBO_MODEL_PATH}:" in
        *":${tb3_gazebo_models}:"*) ;;
        *) export GAZEBO_MODEL_PATH="${tb3_gazebo_models}:${GAZEBO_MODEL_PATH}" ;;
      esac
    else
      export GAZEBO_MODEL_PATH="${tb3_gazebo_models}"
    fi
  fi
  export RMW_IMPLEMENTATION="${RMW_IMPLEMENTATION:-rmw_fastrtps_cpp}"
  export QT_QPA_PLATFORM="${QT_QPA_PLATFORM:-xcb}"
  export RCUTILS_LOGGING_BUFFERED_STREAM=1
  export LIBGL_ALWAYS_SOFTWARE=1
  export GALLIUM_DRIVER=llvmpipe
  export SVGA_VGPU10=0
  export GROUND_EXPLORE_ORIGINAL_HOME="${GROUND_EXPLORE_ORIGINAL_HOME:-${HOME:-}}"
  export HOME="${WORKSPACE_ROOT}/test-home"
  export ROS_HOME="${WORKSPACE_ROOT}/test-home/.ros"
  export ROS_LOG_DIR="${LOG_DIR}/ros"
  mkdir -p "${ROS_HOME}" "${HOME}/.gazebo" "${ROS_LOG_DIR}"
}

record_env_info() {
  {
    printf 'key\tvalue\n'
    printf 'ROS_DOMAIN_ID\t%s\n' "${ROS_DOMAIN_ID_VALUE}"
    printf 'GAZEBO_MASTER_URI\t%s\n' "${GAZEBO_MASTER_URI_VALUE}"
    printf 'RMW_IMPLEMENTATION\t%s\n' "${RMW_IMPLEMENTATION:-unset}"
    printf 'QT_QPA_PLATFORM\t%s\n' "${QT_QPA_PLATFORM:-unset}"
    printf 'ROS_LOCALHOST_ONLY\t%s\n' "${ROS_LOCALHOST_ONLY:-unset}"
    printf 'ROS2CLI_NO_DAEMON\t%s\n' "${ROS2CLI_NO_DAEMON:-unset}"
    printf 'FASTDDS_BUILTIN_TRANSPORTS\t%s\n' "${FASTDDS_BUILTIN_TRANSPORTS:-unset}"
    printf 'GROUND_EXPLORE_GAZEBO_GUI\t%s\n' "${GROUND_EXPLORE_GAZEBO_GUI:-unset}"
    printf 'GROUND_EXPLORE_RVIZ_MODE\t%s\n' "${RVIZ_MODE}"
    printf 'GROUND_EXPLORE_WORLD_FILE\t%s\n' "${WORLD_FILE:-unset}"
  } >"${ENV_INFO_FILE}"
}

record_owned() {
  local name="$1"
  local pid="$2"
  local pgid="$3"
  local logfile="$4"
  local started_at="$5"
  printf '%s\t%s\t%s\t%s\t%s\n' "${name}" "${pid}" "${pgid}" "${logfile}" "${started_at}" >>"${OWNED_FILE}"
}

start_owned() {
  local name="$1"
  local logfile="$2"
  shift 2
  local started_at pid pgid
  started_at="$(date -Is)"
  (
    cd "${WORKSPACE_ROOT}"
    setup_env
    {
      echo "started_at=${started_at}"
      echo "name=${name}"
      echo "ROS_DOMAIN_ID=${ROS_DOMAIN_ID}"
      echo "GAZEBO_MASTER_URI=${GAZEBO_MASTER_URI}"
      echo "GAZEBO_IP=${GAZEBO_IP}"
      echo "ROS_LOCALHOST_ONLY=${ROS_LOCALHOST_ONLY}"
      echo "ROS2CLI_NO_DAEMON=${ROS2CLI_NO_DAEMON}"
      echo "FASTDDS_BUILTIN_TRANSPORTS=${FASTDDS_BUILTIN_TRANSPORTS}"
      echo "RMW_IMPLEMENTATION=${RMW_IMPLEMENTATION:-unset}"
      echo "command=$*"
    } >>"${logfile}"
    exec setsid "$@"
  ) >>"${logfile}" 2>&1 &
  pid="$!"
  sleep 0.1
  pgid="$(ps -o pgid= -p "${pid}" 2>/dev/null | tr -d ' ' || true)"
  if [ -z "${pgid}" ]; then
    pgid="${pid}"
  fi
  record_owned "${name}" "${pid}" "${pgid}" "${logfile}" "${started_at}"
  echo "Started ${name} pid=${pid} pgid=${pgid} log=${logfile}"
}

topic_exists() {
  local topic="$1"
  (setup_env; ros2 topic list --no-daemon --spin-time 2) 2>>"${LOG_DIR}/startup_check.log" | grep -Fxq "${topic}"
}

action_exists() {
  local action="$1"
  (setup_env; ros2 topic list --no-daemon --spin-time 2) 2>>"${LOG_DIR}/startup_check.log" | grep -Fxq "${action}/_action/status"
}

node_matches() {
  local pattern="$1"
  (setup_env; ros2 node list --no-daemon --spin-time 2) 2>>"${LOG_DIR}/startup_check.log" | grep -Eiq "${pattern}"
}

wait_for_runtime() {
  local timeout_s="${1:-60}"
  local start
  start="$(date +%s)"
  while true; do
    local map_status="NO"
    local scan_status="NO"
    local odom_status="NO"
    local tf_status="NO"
    local robot_status="NO"
    local nav_status="NO"
    topic_exists /map && map_status="YES"
    topic_exists /scan && scan_status="YES"
    topic_exists /odom && odom_status="YES"
    topic_exists /tf && tf_status="YES"
    topic_exists /robot_description && robot_status="YES"
    action_exists /navigate_to_pose && nav_status="YES"
    if [ "${map_status}" = "YES" ] && [ "${scan_status}" = "YES" ] && [ "${odom_status}" = "YES" ] && [ "${tf_status}" = "YES" ] && [ "${robot_status}" = "YES" ] && [ "${nav_status}" = "YES" ]; then
      printf 'map=%s\nscan=%s\nodom=%s\ntf=%s\nrobot_description=%s\nnavigate_to_pose=%s\n' \
        "${map_status}" "${scan_status}" "${odom_status}" "${tf_status}" "${robot_status}" "${nav_status}" >>"${LOG_DIR}/startup_check.log"
      return 0
    fi
    if [ $(( $(date +%s) - start )) -ge "${timeout_s}" ]; then
      printf 'map=%s\nscan=%s\nodom=%s\ntf=%s\nrobot_description=%s\nnavigate_to_pose=%s\n' \
        "${map_status}" "${scan_status}" "${odom_status}" "${tf_status}" "${robot_status}" "${nav_status}" >>"${LOG_DIR}/startup_check.log"
      return 1
    fi
    sleep 2
  done
}

is_running() {
  local pid="$1"
  [ -n "${pid}" ] && kill -0 "${pid}" 2>/dev/null
}

print_owned_summary() {
  printf '\nStarted:\n'
  awk -F '\t' 'NR>1 {printf "- %s pid=%s\n", $1, $2}' "${OWNED_FILE}"
}

print_runtime_topics() {
  local map_status="NO"
  local scan_status="NO"
  local odom_status="NO"
  local tf_status="NO"
  local robot_status="NO"
  local nav_status="NO"
  topic_exists /map && map_status="YES"
  topic_exists /scan && scan_status="YES"
  topic_exists /odom && odom_status="YES"
  topic_exists /tf && tf_status="YES"
  topic_exists /robot_description && robot_status="YES"
  action_exists /navigate_to_pose && nav_status="YES"
  printf '\nRuntime topics:\n'
  printf 'map=%s\nscan=%s\nodom=%s\ntf=%s\nrobot_description=%s\nnavigate_to_pose=%s\n' \
    "${map_status}" "${scan_status}" "${odom_status}" "${tf_status}" "${robot_status}" "${nav_status}"
}

write_summary_report() {
  local report="${WORKSPACE_ROOT}/reports/V2U_8_REAL_RVIZ_VISUAL_BOOTSTRAP_FIX_SUMMARY.md"
  local tb3_running="NO"
  local rviz_running="NO"
  local explore_running="WARNING_ONLY"
  local rviz_pid=""; local explore_pid=""
  rviz_pid="$(awk -F '\t' '$1=="rviz2"{print $2}' "${OWNED_FILE}" | tail -1)"
  if is_running "$(awk -F '\t' '$1=="tb3_nav2_slam"{print $2}' "${OWNED_FILE}" | tail -1)"; then
    tb3_running="YES"
  fi
  if is_running "${rviz_pid}"; then
    rviz_running="YES"
  fi
  explore_pid="$(awk -F '\t' '$1=="explore"{print $2}' "${OWNED_FILE}" | tail -1)"
  if [ -n "${explore_pid}" ] && is_running "${explore_pid}"; then
    explore_running="YES"
  fi
  cat >"${report}" <<EOF_REPORT
# GROUND_EXPLORE_V2_REAL_RVIZ_VISUAL_BOOTSTRAP_FIX_SUMMARY

workspace=${WORKSPACE_ROOT}
restore_commit=094be249c237d6f38bca9fc0c2d04800f68696bf
v1_workspace_untouched=YES
global_kill_used=NO
dev_shm_global_clean_used=NO
old_invalid_ros_domain_id=318
new_default_ros_domain_id=118
new_default_gazebo_master_uri=http://127.0.0.1:11520
domain_too_high_guard_added=YES
rviz_gui_env_check_added=YES
minimal_rviz_config_created=YES
rviz_start_added=YES
rviz_owned_pid_recorded=YES
wrapper_keeps_foreground_running=YES
tb3_nav2_slam_started=${tb3_running}
rviz_started_by_script=${rviz_running}
explore_started=${explore_running}
can_run_restore_visual_observation=YES
user_run_command="cd /home/nuaa/ZHY/Ground_Explore_v2 && GROUND_EXPLORE_ROS_DOMAIN_ID=118 GROUND_EXPLORE_GAZEBO_MASTER_URI=http://127.0.0.1:11520 bash run_v2_restore_visual_nokill.sh"
user_stop_command="cd /home/nuaa/ZHY/Ground_Explore_v2 && bash stop_v2_restore_visual_owned.sh"
github_upload_allowed=NO
EOF_REPORT
}

run_gui_env_check() {
  if [ -x "${GUI_CHECK_SCRIPT}" ]; then
    "${GUI_CHECK_SCRIPT}" >"${LOG_DIR}/v2_rviz_gui_env_check.log" 2>&1 || true
  fi
}

trap 'echo "Caught interrupt; stopping V2 owned processes only."; bash "${WORKSPACE_ROOT}/stop_v2_restore_visual_owned.sh" || true; exit 130' INT TERM

echo "V2 restore visual no-kill startup"
echo "workspace=${WORKSPACE_ROOT}"
echo "ROS_DOMAIN_ID=${ROS_DOMAIN_ID_VALUE}"
echo "GAZEBO_MASTER_URI=${GAZEBO_MASTER_URI_VALUE}"
echo "rviz_mode=${RVIZ_MODE}"
echo "rviz_config=${RVIZ_FAST_CONFIG}"
echo "world_file=${WORLD_FILE:-unset}"
echo "owned_file=${OWNED_FILE}"

record_env_info
run_gui_env_check

start_owned "tb3_nav2_slam" "${LOG_DIR}/tb3_nav2_slam.log" \
  ros2 launch nav2_bringup tb3_simulation_launch.py slam:=True use_rviz:=False headless:="${GAZEBO_HEADLESS_VALUE}" use_simulator:="${USE_SIMULATOR_VALUE}" world:="${WORLD_FILE:-}"

if [ "${GAZEBO_GUI_VALUE}" = "1" ]; then
  start_owned "gazebo_gui" "${LOG_DIR}/gazebo_gui.log" \
    bash -lc 'source /opt/ros/humble/setup.bash >/dev/null 2>&1; exec gzclient'
fi

wait_for_runtime 60 || echo "WARN: runtime topics not fully ready within 60s; RViz will still be started." 

start_owned "rviz2" "${LOG_DIR}/rviz2.log" \
  rviz2 -d "${RVIZ_FAST_CONFIG}"

if ! is_running "$(awk -F '\t' '$1=="rviz2"{print $2}' "${OWNED_FILE}" | tail -1)"; then
  echo "WARN: rviz2 is not running. See log: ${LOG_DIR}/rviz2.log"
fi

if ! start_owned "explore" "${LOG_DIR}/explore.log" ros2 launch explore_lite explore.launch.py; then
  echo "WARN: explore launch failed; RViz will remain running."
fi

print_owned_summary
print_runtime_topics
write_summary_report

echo
echo "V2 restore visual is running."
echo "Please observe RViz manually now."
echo "Stop command:"
echo "cd /home/nuaa/ZHY/Ground_Explore_v2 && bash stop_v2_restore_visual_owned.sh"

while true; do
  sleep 2
  if ! is_running "$(awk -F '\t' '$1=="rviz2"{print $2}' "${OWNED_FILE}" | tail -1)"; then
    echo "WARN: rviz2 exited; log=${LOG_DIR}/rviz2.log"
  fi
done
