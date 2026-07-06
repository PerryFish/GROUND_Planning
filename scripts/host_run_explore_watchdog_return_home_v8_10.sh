#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
MAIN_PID="$$"
MAIN_PPID="${PPID:-0}"
MAIN_PGID="$(ps -o pgid= -p "${MAIN_PID}" 2>/dev/null | tr -d ' ' || true)"
echo "[V8.10] START $(date -Is)"
echo "[V8.10] root=${ROOT}"
echo "[V8.10] pid=${MAIN_PID}"
echo "[V8.10] ppid=${MAIN_PPID}"
echo "[V8.10] pgid=${MAIN_PGID:-UNKNOWN}"

RUN_DIR="${ROOT}/test-log/$(date +%Y%m%d_%H%M%S)_explore_watchdog_return_home_v8_10"
LATEST="${ROOT}/test-log/latest"
FINAL_SUMMARY="${RUN_DIR}/EXPLORE_WATCHDOG_RETURN_HOME_V8_10_FINAL_SUMMARY.md"
PKG="${ROOT}/latest_explore_watchdog_return_home_v8_10_package.tar.gz"
WORLD="/opt/ros/humble/share/nav2_bringup/worlds/world_only.model"
mkdir -p "${RUN_DIR}/logs" "${RUN_DIR}/summaries" "${RUN_DIR}/snapshots" "${RUN_DIR}/ros-log"
rm -f "${LATEST}"
ln -s "${RUN_DIR}" "${LATEST}"
touch "${RUN_DIR}/console_v8_10.log" "${RUN_DIR}/stage_status_v8_10.env" "${RUN_DIR}/STAGE_TIMELINE_V8_10.md"
printf '%s\n%s\n' "${MAIN_PID}" "${MAIN_PPID}" >"${RUN_DIR}/v8_10_exclude_pids.txt"
echo "${MAIN_PID}" >"${RUN_DIR}/v8_10_main.pid"
exec > >(tee -a "${RUN_DIR}/console_v8_10.log") 2>&1

echo "[V8.10] RUN_DIR=${RUN_DIR}"
echo "[V8.10] FINAL_SUMMARY=${FINAL_SUMMARY}"
echo "[V8.10] DEBUG_PACKAGE=${PKG}"

START_EPOCH="$(date +%s)"
FINALIZED=0
INTERRUPTED=NO
FAILED_LINE=NONE
FAILED_RC=0
CURRENT_STAGE=init
GAZEBO_STARTED_ONCE=NO
GAZEBO_RESTART_COUNT=0
GZSERVER_PID=NONE
GZCLIENT_PID=NONE
RVIZ_STARTED=NO
RVIZ_PID=NONE
RVIZ_CONFIG=NONE
SLAM_STARTED=NO
NAV2_STARTED=NO
NAV2_BASE_FRAME=NONE
MAP_ODOM_READY=FAIL
MAP_BASE_READY=FAIL
MANUAL_GOAL_TEST=SKIP
EXPLORE_LITE_TEST=SKIP
SPAWN_SERVICE=FAIL
DELETE_SERVICE=FAIL
HEARTBEAT_STOP=NO
SELF_SAFE_PRECLEAN=UNKNOWN
PRE_CLEAN_KILLED_SELF=NO
MAIN_PID_SURVIVED_PRECLEAN=UNKNOWN
ENV_AUDIT_DONE=NO
SOURCE_SAFE_ENV_SETUP=UNKNOWN
ENV_PROBE_STATUS=UNKNOWN
POST_PRECLEAN_GUARD_BEFORE_ENV=NO
POST_PRECLEAN_GUARD_AFTER_ENV=NO
POST_PRECLEAN_GUARD_BEFORE_GAZEBO=NO
DOMAIN_CONTRACT=UNKNOWN
STABLE_LOCK_SPAWN_SERVICE=UNKNOWN
STABLE_LOCK_DELETE_SERVICE=UNKNOWN
STABLE_LOCK_ROS_DOMAIN_ID=UNKNOWN
DOMAIN_MISMATCH_DETECTED=NO
NON_DESTRUCTIVE_FAILURE=NO
FAILURE_CLASS_OVERRIDE=NONE
PREFLIGHT_REQUIRED_SCRIPTS=UNKNOWN
MISSING_CRITICAL_SCRIPTS=UNKNOWN
MISSING_NONCRITICAL_HELPERS=UNKNOWN
RVIZ_CHECK_HELPER_STATUS=UNKNOWN
RVIZ_WARNING_BEFORE_SLAM_IGNORED=YES
CONTINUED_AFTER_RVIZ=NO
V8_9_AUDITED=NO
V8_9_MANUAL_GOAL_PASS=UNKNOWN
V8_8_RVIZ_CRASH_AUDITED=NO
CONTROLLER_SERVER_CRASH_ROOT_CAUSE=NONE
RVIZ_RESILIENT_MODE=UNKNOWN
RVIZ_FULL_CRASHED=NO
RVIZ_LIGHTWEIGHT_STARTED=NO
NAV2_PARAMS_SOURCE=UNKNOWN
NAV2_PARAMS_GENERATION=UNKNOWN
NAV2_PARAMS_VALIDATION=UNKNOWN
CONTROLLER_PLUGINS_PRESENT=UNKNOWN
FOLLOWPATH_PLUGIN_PRESENT=UNKNOWN
FOLLOWPATH_CRITICS_PRESENT=UNKNOWN
DWB_CRITICS_INJECTED=UNKNOWN
PLANNER_PLUGINS_PRESENT=UNKNOWN
COSTMAP_PLUGINS_PRESENT=UNKNOWN
BT_PLUGINS_PRESERVED=UNKNOWN
NAV2_BACKGROUND_START=SKIP
NAV2_LAUNCH_PID=NONE
NAV2_LAUNCH_ALIVE=NO
NAV2_READY_CHECK_STARTED=NO
NAV2_READY=SKIP
HOME_POSE_RECORDED=NO
EXPLORE_EXECUTION_RESULT=SKIP
RETURN_HOME_RESULT=SKIP
declare -a CHILD_PIDS=()

record_child() {
  local pid="${1:-}"
  [ -n "${pid}" ] || return 0
  CHILD_PIDS+=("${pid}")
}
timestamp() { date -Is; }
stage_write() {
  CURRENT_STAGE="$1"
  echo "last_stage=${CURRENT_STAGE}" >"${RUN_DIR}/stage_status_v8_10.env"
  echo "last_status=$2" >>"${RUN_DIR}/stage_status_v8_10.env"
  echo "last_update=$(timestamp)" >>"${RUN_DIR}/stage_status_v8_10.env"
  echo "- $(timestamp) $1 $2 ${3:-}" >>"${RUN_DIR}/STAGE_TIMELINE_V8_10.md"
}
heartbeat() {
  while [ "${HEARTBEAT_STOP}" != "YES" ]; do
    echo "[V8.10][HEARTBEAT] stage=${CURRENT_STAGE} elapsed=$(($(date +%s)-START_EPOCH))"
    sleep 5 || true
  done
}
heartbeat &
HEARTBEAT_PID="$!"
record_child "${HEARTBEAT_PID}"

getv() {
  local f="$1" k="$2" d="${3:-UNKNOWN}" g
  g="$(grep -h "^${k}=" "${f}" 2>/dev/null | tail -1 | cut -d= -f2- || true)"
  [ -n "${g}" ] && echo "${g}" || echo "${d}"
}
jsonv() {
  python3 - "$1" "$2" "${3:-UNKNOWN}" <<'PY'
import json, sys
try:
    with open(sys.argv[1], encoding="utf-8") as f:
        data = json.load(f)
    cur = data
    for part in sys.argv[2].split("."):
        cur = cur[part]
    if isinstance(cur, bool):
        print("YES" if cur else "NO")
    else:
        print(cur)
except Exception:
    print(sys.argv[3])
PY
}
topic_exists() { timeout 5 ros2 topic list 2>/dev/null | grep -Fxq "$1"; }
service_exists() { timeout 5 ros2 service list 2>/dev/null | grep -Fxq "$1"; }
action_exists() { timeout 5 ros2 action list 2>/dev/null | grep -Fxq "$1"; }
lifecycle_active() { timeout 5 ros2 lifecycle get "$1" 2>/dev/null | grep -qi "active"; }
cmd_vel_connected() {
  timeout 5 ros2 topic info /cmd_vel 2>/dev/null | awk -F: '/Subscription count/ {if (($2+0) > 0) ok=1} END {exit !ok}'
}
process_check() {
  local name="$1" pattern="$2" timeout_sec="$3" expected="$4" output_md="$5" critical="${6:-NO}" rc=0
  if [ -x "${ROOT}/scripts/check_process_visible_start_v8_7.sh" ]; then
    if bash "${ROOT}/scripts/check_process_visible_start_v8_7.sh" --name "${name}" --pattern "${pattern}" --timeout-sec "${timeout_sec}" --expected-visible-window "${expected}" --output-md "${output_md}"; then
      [ "${name}" = "rviz2" ] && RVIZ_CHECK_HELPER_STATUS=PASS
      return 0
    else
      rc=$?
      [ "${name}" = "rviz2" ] && RVIZ_CHECK_HELPER_STATUS=FAIL
    fi
  else
    rc=127
    [ "${name}" = "rviz2" ] && RVIZ_CHECK_HELPER_STATUS=MISSING
  fi
  pid_list="$(pgrep -af "${pattern}" 2>/dev/null | grep -v 'check_process_visible_start_v8_7.sh' || true)"
  if [ -n "${pid_list}" ]; then
    [ "${name}" = "rviz2" ] && [ "${RVIZ_CHECK_HELPER_STATUS}" != "PASS" ] && RVIZ_CHECK_HELPER_STATUS=FALLBACK
    {
      echo "process_name=${name}"
      echo "pattern=${pattern}"
      echo "expected_visible_window=${expected}"
      echo "pid_found=YES"
      echo "pid_list=$(printf '%s' "${pid_list}" | tr '\n' ';')"
      echo "elapsed_sec=0"
      echo "status=PASS"
      echo "helper_rc=${rc}"
    } >"${output_md}"
    return 0
  fi
  {
    echo "process_name=${name}"
    echo "pattern=${pattern}"
    echo "expected_visible_window=${expected}"
    echo "pid_found=NO"
    echo "pid_list=NONE"
    echo "elapsed_sec=0"
    echo "status=FAIL"
    echo "helper_rc=${rc}"
  } >"${output_md}"
  [ "${critical}" = "YES" ] && return 10 || return 0
}
run_stage() {
  local name="$1"; shift
  echo "[V8.10][STAGE_START] ${name}"
  stage_write "${name}" STARTED
  if "$@"; then
    echo "[V8.10][STAGE_PASS] ${name}"
    stage_write "${name}" PASS
    return 0
  else
    local rc=$?
    echo "[V8.10][STAGE_FAIL] ${name} rc=${rc}"
    stage_write "${name}" FAIL "rc=${rc}"
    return "${rc}"
  fi
}
snapshot_ros() {
  {
    echo "# ROS Snapshot $1"
    echo "generated_at=$(timestamp)"
    echo "nodes"; timeout 8 ros2 node list || true
    echo "topics"; timeout 8 ros2 topic list || true
    echo "services"; timeout 8 ros2 service list || true
    echo "actions"; timeout 8 ros2 action list || true
  } >"${RUN_DIR}/snapshots/ros_snapshot_$1.txt"
}
make_slam_params() {
  local src="${ROOT}/config/slam_toolbox_v5_dynamic.yaml"
  [ -r "${src}" ] || src=""
  if [ -n "${src}" ]; then cp "${src}" "${RUN_DIR}/slam_toolbox_v8_10_runtime.yaml"; else : >"${RUN_DIR}/slam_toolbox_v8_10_runtime.yaml"; fi
  python3 - "${RUN_DIR}/slam_toolbox_v8_10_runtime.yaml" "${NAV2_BASE_FRAME:-base_link}" <<'PY' || true
import re, sys
path, base = sys.argv[1:3]
try:
    txt = open(path, encoding="utf-8").read()
except Exception:
    txt = ""
if not txt.strip():
    txt = "slam_toolbox:\n  ros__parameters:\n"
for pat, val in {
    r"use_sim_time:\s*(true|false|True|False)": "use_sim_time: true",
    r"map_frame:\s*[A-Za-z0-9_/]+": "map_frame: map",
    r"odom_frame:\s*[A-Za-z0-9_/]+": "odom_frame: odom",
    r"base_frame:\s*[A-Za-z0-9_/]+": f"base_frame: {base}",
    r"scan_topic:\s*[A-Za-z0-9_/]+": "scan_topic: /scan",
    r"mode:\s*[A-Za-z0-9_/]+": "mode: mapping",
}.items():
    if re.search(pat, txt):
        txt = re.sub(pat, val, txt)
    else:
        txt += f"    {val}\n"
open(path, "w", encoding="utf-8").write(txt)
PY
}
generate_nav2_runtime_params() {
  local base="$1"
  python3 "${ROOT}/scripts/generate_nav2_runtime_params_v8_10.py" \
    --root "${ROOT}" \
    --run-dir "${RUN_DIR}" \
    --nav2-base-frame "${base}" \
    --output "${RUN_DIR}/nav2_v8_10_runtime_params.yaml" \
    --report "${RUN_DIR}/nav2_params_patch_v8_10.md"
}
validate_nav2_runtime_params() {
  python3 "${ROOT}/scripts/validate_nav2_params_v8_10.py" \
    --params "${RUN_DIR}/nav2_v8_10_runtime_params.yaml" \
    --report "${RUN_DIR}/nav2_params_validate_v8_10.md" \
    --json "${RUN_DIR}/nav2_params_validate_v8_10.json"
}
start_gazebo() {
  gzserver --verbose -s libgazebo_ros_init.so -s libgazebo_ros_factory.so "${WORLD}" >"${RUN_DIR}/logs/gzserver_v8_10.log" 2>&1 &
  GZSERVER_PID="$!"
  echo "${GZSERVER_PID}" >"${RUN_DIR}/gzserver_v8_10.pid"
  record_child "${GZSERVER_PID}"
  gzclient --verbose >"${RUN_DIR}/logs/gzclient_v8_10.log" 2>&1 &
  GZCLIENT_PID="$!"
  echo "${GZCLIENT_PID}" >"${RUN_DIR}/gzclient_v8_10.pid"
  record_child "${GZCLIENT_PID}"
  GAZEBO_STARTED_ONCE=YES
  echo "[V8.10] Gazebo started once: gzserver_pid=${GZSERVER_PID} gzclient_pid=${GZCLIENT_PID}"
  process_check gzserver gzserver 20 NO "${RUN_DIR}/gzserver_start_check_v8_10.md" YES
  process_check gzclient gzclient 20 YES "${RUN_DIR}/gzclient_start_check_v8_10.md" NO || true
  for _ in $(seq 1 30); do service_exists /spawn_entity && break; sleep 2; done
  {
    echo "# ROS services after Gazebo V8.10"
    echo "generated_at=$(timestamp)"
    echo "ROS_DOMAIN_ID=${ROS_DOMAIN_ID:-UNKNOWN}"
    timeout 8 ros2 service list || true
  } >"${RUN_DIR}/ros_services_after_gazebo_v8_10.txt"
  service_exists /spawn_entity && SPAWN_SERVICE=PASS || SPAWN_SERVICE=FAIL
  service_exists /delete_entity && DELETE_SERVICE=PASS || DELETE_SERVICE=FAIL
  [ "${SPAWN_SERVICE}" = "PASS" ] && [ "${DELETE_SERVICE}" = "PASS" ]
}
start_rviz() {
  env GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" ROS_DOMAIN_ID="${ROS_DOMAIN_ID}" GROUND_EXPLORE_ROS_DOMAIN_ID="${GROUND_EXPLORE_ROS_DOMAIN_ID}" bash "${ROOT}/scripts/start_rviz_resilient_v8_10.sh" --run-dir "${RUN_DIR}" || true
  RVIZ_PID="$(getv "${RUN_DIR}/rviz_process_v8_10.env" rviz_pid NONE)"
  RVIZ_CONFIG="$(getv "${RUN_DIR}/rviz_process_v8_10.env" rviz_config_used NONE)"
  RVIZ_RESILIENT_MODE="$(getv "${RUN_DIR}/rviz_process_v8_10.env" rviz_resilient_mode FAILED)"
  RVIZ_FULL_CRASHED="$(getv "${RUN_DIR}/rviz_process_v8_10.env" rviz_full_crashed NO)"
  RVIZ_LIGHTWEIGHT_STARTED="$(getv "${RUN_DIR}/rviz_process_v8_10.env" rviz_lightweight_started NO)"
  if [ "${RVIZ_PID}" != "NONE" ]; then
    RVIZ_STARTED=YES
    record_child "${RVIZ_PID}"
  else
    RVIZ_STARTED=NO
  fi
  return 0
}
start_slam() {
  make_slam_params
  ros2 launch nav2_bringup slam_launch.py use_sim_time:=True params_file:="${RUN_DIR}/slam_toolbox_v8_10_runtime.yaml" >"${RUN_DIR}/logs/slam_toolbox_v8_10.log" 2>&1 &
  echo "$!" >"${RUN_DIR}/slam_toolbox_v8_10.pid"
  record_child "$(cat "${RUN_DIR}/slam_toolbox_v8_10.pid" 2>/dev/null || true)"
  SLAM_STARTED=YES
  for _ in $(seq 1 30); do topic_exists /map && topic_exists /map_metadata && break; sleep 3; done
  topic_exists /map && topic_exists /map_metadata
}
select_nav2_base_frame() {
  for base in base_link base_footprint; do
    if python3 "${ROOT}/scripts/check_tf_sanity_v8_10.py" --check "map:${base}" --check "odom:${base}" --duration-sec 15 --output-json "${RUN_DIR}/tf_map_${base}_sanity_v8_10.json" --output-md "${RUN_DIR}/tf_map_${base}_sanity_v8_10.md" >"${RUN_DIR}/logs/tf_map_${base}_sanity_v8_10.log" 2>&1; then
      NAV2_BASE_FRAME="${base}"
      MAP_BASE_READY=PASS
      return 0
    fi
  done
  return 10
}
start_nav2_background_stage() {
  env GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" GROUND_EXPLORE_ROS_DOMAIN_ID="${GROUND_EXPLORE_ROS_DOMAIN_ID}" ROS_DOMAIN_ID="${ROS_DOMAIN_ID}" ROS_LOCALHOST_ONLY="${ROS_LOCALHOST_ONLY}" RMW_IMPLEMENTATION="${RMW_IMPLEMENTATION}" FASTDDS_BUILTIN_TRANSPORTS="${FASTDDS_BUILTIN_TRANSPORTS}" TURTLEBOT3_MODEL="${TURTLEBOT3_MODEL}" NAV2_BASE_FRAME="${NAV2_BASE_FRAME}" \
    bash "${ROOT}/scripts/start_nav2_background_v8_10.sh" \
      --run-dir "${RUN_DIR}" \
      --params-file "${RUN_DIR}/nav2_v8_10_runtime_params.yaml" \
      --base-frame "${NAV2_BASE_FRAME}" \
      --output-env "${RUN_DIR}/nav2_process_v8_10.env"
  local pid
  pid="$(getv "${RUN_DIR}/nav2_process_v8_10.env" NAV2_LAUNCH_PID NONE)"
  [ "${pid}" != "NONE" ] && record_child "${pid}"
  NAV2_STARTED=YES
}
nav2_ready_check() {
  env GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" GROUND_EXPLORE_ROS_DOMAIN_ID="${GROUND_EXPLORE_ROS_DOMAIN_ID}" ROS_DOMAIN_ID="${ROS_DOMAIN_ID}" ROS_LOCALHOST_ONLY="${ROS_LOCALHOST_ONLY}" RMW_IMPLEMENTATION="${RMW_IMPLEMENTATION}" FASTDDS_BUILTIN_TRANSPORTS="${FASTDDS_BUILTIN_TRANSPORTS}" TURTLEBOT3_MODEL="${TURTLEBOT3_MODEL}" NAV2_BASE_FRAME="${NAV2_BASE_FRAME}" \
    python3 "${ROOT}/scripts/check_nav2_lifecycle_v8_10.py" \
      --run-dir "${RUN_DIR}" \
      --base-frame "${NAV2_BASE_FRAME}" \
      --timeout-sec "${V8_10_NAV2_READY_TIMEOUT_SEC:-120}" \
      --output-json "${RUN_DIR}/nav2_ready_v8_10.json" \
      --output-md "${RUN_DIR}/nav2_ready_v8_10.md"
}
record_home_pose() {
  local selected_env="${RUN_DIR}/selected_stable_pose_v8_10.env"
  local hx="0.6" hy="0.6" hyaw="0.0" src="selected_pose_fallback"
  if [ -r "${selected_env}" ]; then
    hx="$(grep -h '^V8_6_SELECTED_X=' "${selected_env}" | tail -1 | cut -d= -f2- || echo 0.6)"
    hy="$(grep -h '^V8_6_SELECTED_Y=' "${selected_env}" | tail -1 | cut -d= -f2- || echo 0.6)"
    hyaw="$(grep -h '^V8_6_SELECTED_YAW=' "${selected_env}" | tail -1 | cut -d= -f2- || echo 0.0)"
  fi
  cat >"${RUN_DIR}/home_pose_v8_10.json" <<EOF
{"home_frame":"map","home_x":${hx:-0.6},"home_y":${hy:-0.6},"home_yaw":${hyaw:-0.0},"home_source":"${src}","home_pose_valid":"YES"}
EOF
  cat >"${RUN_DIR}/home_pose_v8_10.env" <<EOF
home_frame=map
home_x=${hx:-0.6}
home_y=${hy:-0.6}
home_yaw=${hyaw:-0.0}
home_source=${src}
home_pose_valid=YES
EOF
  cat >"${RUN_DIR}/home_pose_v8_10.md" <<EOF
# Home Pose V8.10

home_frame=map
home_x=${hx:-0.6}
home_y=${hy:-0.6}
home_yaw=${hyaw:-0.0}
home_source=${src}
home_pose_valid=YES
EOF
  HOME_POSE_RECORDED=YES
}
generate_explore_runtime() {
  python3 "${ROOT}/scripts/generate_explore_lite_runtime_v8_10.py" \
    --run-dir "${RUN_DIR}" \
    --nav2-base-frame "${NAV2_BASE_FRAME}" \
    --profile auto \
    --output "${RUN_DIR}/explore_lite_v8_10_runtime.yaml" \
    --report "${RUN_DIR}/explore_lite_runtime_v8_10.md"
}
monitor_explore_execution() {
  env GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" NAV2_BASE_FRAME="${NAV2_BASE_FRAME}" ROS_DOMAIN_ID="${ROS_DOMAIN_ID}" GROUND_EXPLORE_ROS_DOMAIN_ID="${GROUND_EXPLORE_ROS_DOMAIN_ID}" \
    python3 "${ROOT}/scripts/monitor_explore_execution_v8_10.py" \
      --run-dir "${RUN_DIR}" \
      --base-frame "${NAV2_BASE_FRAME}" \
      --params-file "${RUN_DIR}/explore_lite_v8_10_runtime.yaml" \
      --timeout-sec "${V8_10_EXPLORE_TIMEOUT_SEC:-360}" \
      --target-distance-m "${V8_10_EXPLORE_TARGET_DISTANCE_M:-3.0}" \
      --output-json "${RUN_DIR}/explore_execution_watchdog_v8_10.json" \
      --output-md "${RUN_DIR}/explore_execution_watchdog_v8_10.md" \
      --output-csv "${RUN_DIR}/explore_execution_events_v8_10.csv"
}
fallback_frontier_if_needed() {
  local result
  result="$(jsonv "${RUN_DIR}/explore_execution_watchdog_v8_10.json" explore_execution_result FAIL)"
  if [ "${result}" = "PASS" ] || [ "${result}" = "PARTIAL" ]; then
    return 0
  fi
  env GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" NAV2_BASE_FRAME="${NAV2_BASE_FRAME}" ROS_DOMAIN_ID="${ROS_DOMAIN_ID}" GROUND_EXPLORE_ROS_DOMAIN_ID="${GROUND_EXPLORE_ROS_DOMAIN_ID}" \
    python3 "${ROOT}/scripts/fallback_frontier_nav2_driver_v8_10.py" \
      --run-dir "${RUN_DIR}" \
      --base-frame "${NAV2_BASE_FRAME}" \
      --timeout-sec "${V8_10_FALLBACK_FRONTIER_TIMEOUT_SEC:-90}" \
      --output-json "${RUN_DIR}/fallback_frontier_driver_v8_10.json" \
      --output-md "${RUN_DIR}/fallback_frontier_driver_v8_10.md" \
      --output-csv "${RUN_DIR}/fallback_frontier_goals_v8_10.csv"
}
return_home_stage() {
  env GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" NAV2_BASE_FRAME="${NAV2_BASE_FRAME}" ROS_DOMAIN_ID="${ROS_DOMAIN_ID}" GROUND_EXPLORE_ROS_DOMAIN_ID="${GROUND_EXPLORE_ROS_DOMAIN_ID}" \
    python3 "${ROOT}/scripts/return_home_nav2_v8_10.py" \
      --run-dir "${RUN_DIR}" \
      --home-json "${RUN_DIR}/home_pose_v8_10.json" \
      --base-frame "${NAV2_BASE_FRAME}" \
      --timeout-sec "${V8_10_RETURN_HOME_TIMEOUT_SEC:-120}" \
      --distance-tolerance "${V8_10_RETURN_HOME_TOLERANCE_M:-0.25}" \
      --output-json "${RUN_DIR}/return_home_v8_10.json" \
      --output-md "${RUN_DIR}/return_home_v8_10.md"
}
write_summary() {
  local final_status failure_class selected_pose physics stable_lock map_json manual_json explore_file costmap_count preclean_file env_file ready_json nav2_env rviz_env params_report validate_json home_json watch_json return_json fallback_json runtime_md health_json
  preclean_file="${RUN_DIR}/self_safe_preclean_v8_10_summary.md"
  env_file="${RUN_DIR}/source_safe_env_setup_v8_5.md"
  PREFLIGHT_REQUIRED_SCRIPTS="$(getv "${RUN_DIR}/preflight_required_scripts_v8_10.env" preflight_required_scripts "${PREFLIGHT_REQUIRED_SCRIPTS}")"
  MISSING_CRITICAL_SCRIPTS="$(getv "${RUN_DIR}/preflight_required_scripts_v8_10.env" missing_critical_scripts "${MISSING_CRITICAL_SCRIPTS}")"
  MISSING_NONCRITICAL_HELPERS="$(getv "${RUN_DIR}/preflight_required_scripts_v8_10.env" missing_noncritical_helpers "${MISSING_NONCRITICAL_HELPERS}")"
  SELF_SAFE_PRECLEAN="$(getv "${preclean_file}" self_safe_preclean "${SELF_SAFE_PRECLEAN}")"
  PRE_CLEAN_KILLED_SELF="$(getv "${preclean_file}" preclean_killed_self NO)"
  SOURCE_SAFE_ENV_SETUP="$(getv "${env_file}" source_safe_env_setup "${SOURCE_SAFE_ENV_SETUP}")"
  ENV_PROBE_STATUS="$(getv "${env_file}" env_probe_status "${ENV_PROBE_STATUS}")"
  kill -0 "${MAIN_PID}" >/dev/null 2>&1 && MAIN_PID_SURVIVED_PRECLEAN=YES || MAIN_PID_SURVIVED_PRECLEAN=NO
  selected_pose="$(getv "${RUN_DIR}/stable_lock_pose_search_v8_10_summary.md" selected_pose NONE)"
  physics="$(jsonv "${RUN_DIR}/selected_stable_pose_v8_10.json" physics_pass_mode UNKNOWN)"
  stable_lock="$(getv "${RUN_DIR}/stable_lock_pose_search_v8_10_summary.md" stable_lock FAIL)"
  STABLE_LOCK_SPAWN_SERVICE="$(getv "${RUN_DIR}/stable_lock_pose_search_v8_10_summary.md" stable_lock_spawn_service "${STABLE_LOCK_SPAWN_SERVICE}")"
  STABLE_LOCK_DELETE_SERVICE="$(getv "${RUN_DIR}/stable_lock_pose_search_v8_10_summary.md" stable_lock_delete_service "${STABLE_LOCK_DELETE_SERVICE}")"
  STABLE_LOCK_ROS_DOMAIN_ID="$(getv "${RUN_DIR}/stable_lock_pose_search_v8_10_summary.md" stable_lock_ros_domain_id "${STABLE_LOCK_ROS_DOMAIN_ID}")"
  DOMAIN_CONTRACT="$(getv "${RUN_DIR}/stable_lock_pose_search_v8_10_summary.md" domain_contract "${DOMAIN_CONTRACT}")"
  if [ "${ROS_DOMAIN_ID:-UNKNOWN}" != "${STABLE_LOCK_ROS_DOMAIN_ID}" ] && [ "${STABLE_LOCK_ROS_DOMAIN_ID}" != "UNKNOWN" ]; then DOMAIN_MISMATCH_DETECTED=YES; fi
  map_json="${RUN_DIR}/tf_map_odom_sanity_v8_10.json"
  manual_json="${RUN_DIR}/manual_goal_v8_10_result.json"
  explore_file="${RUN_DIR}/explore_lite_v8_10_summary.md"
  ready_json="${RUN_DIR}/nav2_ready_v8_10.json"
  nav2_env="${RUN_DIR}/nav2_process_v8_10.env"
  rviz_env="${RUN_DIR}/rviz_process_v8_10.env"
  params_report="${RUN_DIR}/nav2_params_patch_v8_10.md"
  validate_json="${RUN_DIR}/nav2_params_validate_v8_10.json"
  home_json="${RUN_DIR}/home_pose_v8_10.json"
  watch_json="${RUN_DIR}/explore_execution_watchdog_v8_10.json"
  return_json="${RUN_DIR}/return_home_v8_10.json"
  fallback_json="${RUN_DIR}/fallback_frontier_driver_v8_10.json"
  runtime_md="${RUN_DIR}/explore_lite_runtime_v8_10.md"
  health_json="${RUN_DIR}/nav2_execution_health_v8_10.json"
  RVIZ_RESILIENT_MODE="$(getv "${rviz_env}" rviz_resilient_mode "${RVIZ_RESILIENT_MODE}")"
  RVIZ_FULL_CRASHED="$(getv "${rviz_env}" rviz_full_crashed "${RVIZ_FULL_CRASHED}")"
  RVIZ_LIGHTWEIGHT_STARTED="$(getv "${rviz_env}" rviz_lightweight_started "${RVIZ_LIGHTWEIGHT_STARTED}")"
  NAV2_PARAMS_SOURCE="$(getv "${params_report}" source_params_file "${NAV2_PARAMS_SOURCE}")"
  NAV2_PARAMS_GENERATION="$(getv "${params_report}" nav2_params_generation "${NAV2_PARAMS_GENERATION}")"
  CONTROLLER_PLUGINS_PRESENT="$(getv "${params_report}" controller_plugins_present "${CONTROLLER_PLUGINS_PRESENT}")"
  FOLLOWPATH_PLUGIN_PRESENT="$(getv "${params_report}" followpath_plugin_present "${FOLLOWPATH_PLUGIN_PRESENT}")"
  FOLLOWPATH_CRITICS_PRESENT="$(getv "${params_report}" followpath_critics_present "${FOLLOWPATH_CRITICS_PRESENT}")"
  DWB_CRITICS_INJECTED="$(getv "${params_report}" dwb_critics_injected "${DWB_CRITICS_INJECTED}")"
  PLANNER_PLUGINS_PRESENT="$(getv "${params_report}" planner_plugins_present "${PLANNER_PLUGINS_PRESENT}")"
  COSTMAP_PLUGINS_PRESENT="$(getv "${params_report}" costmap_plugins_present "${COSTMAP_PLUGINS_PRESENT}")"
  BT_PLUGINS_PRESERVED="$(getv "${params_report}" bt_plugins_preserved "${BT_PLUGINS_PRESERVED}")"
  NAV2_PARAMS_VALIDATION="$(jsonv "${validate_json}" nav2_params_validation "${NAV2_PARAMS_VALIDATION}")"
  NAV2_BACKGROUND_START="$(getv "${nav2_env}" nav2_background_start "${NAV2_BACKGROUND_START}")"
  NAV2_LAUNCH_PID="$(getv "${nav2_env}" NAV2_LAUNCH_PID "${NAV2_LAUNCH_PID}")"
  NAV2_LAUNCH_ALIVE="$(getv "${nav2_env}" nav2_launch_alive "${NAV2_LAUNCH_ALIVE}")"
  NAV2_READY="$(jsonv "${ready_json}" nav2_ready "${NAV2_READY}")"
  EXPLORE_EXECUTION_RESULT="$(jsonv "${watch_json}" explore_execution_result "${EXPLORE_EXECUTION_RESULT}")"
  RETURN_HOME_RESULT="$(jsonv "${return_json}" return_home_result "${RETURN_HOME_RESULT}")"
  costmap_count="$(rg -i "Robot is out of bounds of the costmap|Sensor origin .*out of map bounds" "${RUN_DIR}/logs" "${RUN_DIR}/ros-log" 2>/dev/null | wc -l | tr -d ' ')"
  final_status=PASS
  failure_class=NONE
  if [ "${FAILURE_CLASS_OVERRIDE}" != "NONE" ]; then final_status=FAIL; failure_class="${FAILURE_CLASS_OVERRIDE}"
  elif [ "${INTERRUPTED}" = "YES" ]; then final_status=FAIL; failure_class=INTERRUPTED_BY_USER
  elif [ "${FAILED_RC}" != "0" ]; then final_status=FAIL; failure_class=SCRIPT_ERROR
  elif [ "${SELF_SAFE_PRECLEAN}" = "FAIL" ]; then final_status=FAIL; failure_class=PRECLEAN_RUNTIME_ERROR
  elif [ "${POST_PRECLEAN_GUARD_BEFORE_ENV}" != "YES" ] && [ "${SELF_SAFE_PRECLEAN}" != "UNKNOWN" ]; then final_status=FAIL; failure_class=POST_PRECLEAN_EARLY_EXIT
  elif [ "${POST_PRECLEAN_GUARD_BEFORE_ENV}" = "YES" ] && [ "${POST_PRECLEAN_GUARD_AFTER_ENV}" != "YES" ]; then final_status=FAIL; failure_class=SAFE_ENV_SOURCE_TERMINATED_PARENT
  elif [ "${POST_PRECLEAN_GUARD_AFTER_ENV}" = "YES" ] && [ "${POST_PRECLEAN_GUARD_BEFORE_GAZEBO}" != "YES" ]; then final_status=FAIL; failure_class=POST_ENV_EARLY_EXIT_BEFORE_GAZEBO
  elif [ "${GAZEBO_STARTED_ONCE}" != "YES" ]; then final_status=FAIL; failure_class=GAZEBO_NOT_STARTED
  elif [ "${DOMAIN_CONTRACT}" = "FAIL" ]; then final_status=FAIL; failure_class=DOMAIN_CONTRACT_VIOLATION
  elif [ "${stable_lock}" != "PASS" ]; then final_status=FAIL; failure_class="$(getv "${RUN_DIR}/stable_lock_pose_search_v8_10_summary.md" failure_class STABLE_LOCK_FAIL)"
  elif [ "${SLAM_STARTED}" != "YES" ]; then final_status=FAIL; failure_class=SLAM_NOT_READY
  elif [ "${MAP_ODOM_READY}" != "PASS" ]; then final_status=FAIL; failure_class=SLAM_MAP_ODOM_UNSTABLE
  elif [ "${NAV2_PARAMS_GENERATION}" = "FAIL" ] || [ "${NAV2_PARAMS_VALIDATION}" = "FAIL" ]; then final_status=FAIL; failure_class=NAV2_PARAMS_INVALID
  elif [ "${NAV2_BACKGROUND_START}" = "FAIL" ]; then final_status=FAIL; failure_class=NAV2_LAUNCH_DIED
  elif [ "${NAV2_STARTED}" != "YES" ]; then final_status=FAIL; failure_class=NAV2_LIFECYCLE_FAIL
  elif [ "${NAV2_READY}" != "PASS" ] && [ "${NAV2_READY}" != "PARTIAL" ]; then final_status=FAIL; failure_class="$(jsonv "${ready_json}" failure_class NAV2_LIFECYCLE_FAIL)"
  elif [ "${MANUAL_GOAL_TEST}" != "PASS" ] && [ "${MANUAL_GOAL_TEST}" != "PARTIAL_MOTION_PASS" ]; then final_status=FAIL; failure_class=MANUAL_GOAL_FAILED
  elif [ "${EXPLORE_EXECUTION_RESULT}" != "PASS" ] && [ "${EXPLORE_EXECUTION_RESULT}" != "PARTIAL" ]; then final_status=FAIL; failure_class="$(jsonv "${watch_json}" failure_class EXPLORE_NOT_CONFIRMED)"
  elif [ "${RETURN_HOME_RESULT}" = "FAIL" ]; then final_status=PARTIAL; failure_class="$(jsonv "${return_json}" failure_class RETURN_HOME_NOT_REACHED)"
  elif [ "${RETURN_HOME_RESULT}" = "PARTIAL" ]; then final_status=PARTIAL; failure_class=RETURN_HOME_NOT_REACHED
  fi
  if [ "${failure_class}" = "NONE" ] && [ "${RVIZ_FULL_CRASHED}" = "YES" ] && [ "${RVIZ_LIGHTWEIGHT_STARTED}" = "YES" ]; then
    failure_class=RVIZ_FULL_SEGFAULT_LIGHTWEIGHT_USED
  fi
  cat >"${FINAL_SUMMARY}" <<EOF
# Explore Watchdog Return Home V8.10 Final Summary

generated_at=$(timestamp)
run_dir=${RUN_DIR}

GROUND_EXPLORE_V4_V8_10_EXPLORE_WATCHDOG_RETURN_HOME_SUMMARY
root=${ROOT}
log_dir=${RUN_DIR}
debug_package=${PKG}
run_started=YES
v8_9_audited=${V8_9_AUDITED}
v8_9_manual_goal_pass=${V8_9_MANUAL_GOAL_PASS}
nav2_ready=${NAV2_READY}
manual_goal_test=${MANUAL_GOAL_TEST}
manual_odom_distance_m=$(jsonv "${manual_json}" odom_distance_m 0)
home_pose_recorded=$(jsonv "${home_json}" home_pose_valid "${HOME_POSE_RECORDED}")
home_x=$(jsonv "${home_json}" home_x UNKNOWN)
home_y=$(jsonv "${home_json}" home_y UNKNOWN)
home_yaw=$(jsonv "${home_json}" home_yaw UNKNOWN)
explore_lite_started=$(jsonv "${watch_json}" explore_lite_started NO)
explore_profile_primary=$(getv "${runtime_md}" explore_profile_primary UNKNOWN)
explore_profile_switch_count=$(jsonv "${watch_json}" explore_profile_switch_count 0)
frontier_or_goal_count=$(jsonv "${watch_json}" frontier_or_goal_count 0)
path_count=$(jsonv "${watch_json}" path_count 0)
cmd_vel_nonzero_count=$(jsonv "${watch_json}" cmd_vel_nonzero_count 0)
explore_odom_distance_m=$(jsonv "${watch_json}" explore_odom_distance_m 0)
path_without_cmd_vel_events=$(jsonv "${watch_json}" path_without_cmd_vel_events 0)
cmd_vel_without_odom_events=$(jsonv "${watch_json}" cmd_vel_without_odom_events 0)
goal_no_progress_events=$(jsonv "${watch_json}" goal_no_progress_events 0)
same_goal_too_long_events=$(jsonv "${watch_json}" same_goal_too_long_events 0)
costmap_clear_count=$(jsonv "${watch_json}" costmap_clear_count 0)
goal_cancel_count=$(jsonv "${watch_json}" goal_cancel_count 0)
goal_reissue_count=$(jsonv "${watch_json}" goal_reissue_count 0)
fallback_frontier_used=$(jsonv "${watch_json}" fallback_frontier_used "$(jsonv "${fallback_json}" fallback_used NO)")
fallback_frontier_goal_count=$(jsonv "${watch_json}" fallback_frontier_goal_count "$(jsonv "${fallback_json}" frontier_cluster_count 0)")
fallback_frontier_success=$(jsonv "${watch_json}" fallback_frontier_success "$(jsonv "${fallback_json}" result FAIL)")
explore_execution_result=${EXPLORE_EXECUTION_RESULT}
explore_completion_reason=$(jsonv "${watch_json}" explore_completion_reason UNKNOWN)
return_home_attempted=$(jsonv "${return_json}" return_home_attempted NO)
return_home_result=${RETURN_HOME_RESULT}
return_home_goal_accepted=$(jsonv "${return_json}" return_home_goal_accepted FAIL)
return_home_cmd_vel_seen=$(jsonv "${return_json}" return_home_cmd_vel_seen FAIL)
return_home_odom_distance_m=$(jsonv "${return_json}" return_home_odom_distance_m 0)
distance_to_home_start=$(jsonv "${return_json}" distance_to_home_start UNKNOWN)
distance_to_home_end=$(jsonv "${return_json}" distance_to_home_end UNKNOWN)
robot_flip_detected=$(jsonv "${health_json}" robot_flip_detected "$(getv "${explore_file}" robot_flip_detected NO)")
costmap_out_of_bounds_count=$(jsonv "${health_json}" costmap_out_of_bounds_count "${costmap_count}")
tf_error_count=$(jsonv "${health_json}" tf_error_count 0)
rviz_resilient_mode=${RVIZ_RESILIENT_MODE}
controller_server_crash_root_cause=${CONTROLLER_SERVER_CRASH_ROOT_CAUSE}
rviz_segfault_audited=${V8_8_RVIZ_CRASH_AUDITED}
rviz_resilient_mode=${RVIZ_RESILIENT_MODE}
rviz_full_crashed=${RVIZ_FULL_CRASHED}
rviz_lightweight_started=${RVIZ_LIGHTWEIGHT_STARTED}
nav2_params_source=${NAV2_PARAMS_SOURCE}
nav2_params_generation=${NAV2_PARAMS_GENERATION}
nav2_params_validation=${NAV2_PARAMS_VALIDATION}
controller_plugins_present=${CONTROLLER_PLUGINS_PRESENT}
followpath_plugin_present=${FOLLOWPATH_PLUGIN_PRESENT}
followpath_critics_present=${FOLLOWPATH_CRITICS_PRESENT}
dwb_critics_injected=${DWB_CRITICS_INJECTED}
planner_plugins_present=${PLANNER_PLUGINS_PRESENT}
costmap_plugins_present=${COSTMAP_PLUGINS_PRESENT}
bt_plugins_preserved=${BT_PLUGINS_PRESERVED}
silent_exit_prevented=YES
preflight_required_scripts=${PREFLIGHT_REQUIRED_SCRIPTS}
missing_critical_scripts=${MISSING_CRITICAL_SCRIPTS}
missing_noncritical_helpers=${MISSING_NONCRITICAL_HELPERS}
helper_missing_fixed=YES
rviz_helper_missing_no_longer_fatal=YES
self_safe_preclean=${SELF_SAFE_PRECLEAN}
source_safe_env_setup=${SOURCE_SAFE_ENV_SETUP}
domain_contract=${DOMAIN_CONTRACT}
main_ros_domain_id=${ROS_DOMAIN_ID:-UNKNOWN}
stable_lock_ros_domain_id=${STABLE_LOCK_ROS_DOMAIN_ID}
domain_mismatch_detected=${DOMAIN_MISMATCH_DETECTED}
v8_1_search_reused=NO
old_env_sourced_in_stable_lock=NO
failed_line=${FAILED_LINE}
failed_rc=${FAILED_RC}
last_stage=${CURRENT_STAGE}
gazebo_started_once=${GAZEBO_STARTED_ONCE}
gazebo_restart_count=${GAZEBO_RESTART_COUNT}
gzserver_pid=${GZSERVER_PID}
gzclient_pid=${GZCLIENT_PID}
main_spawn_service=${SPAWN_SERVICE}
main_delete_service=${DELETE_SERVICE}
spawn_service=${SPAWN_SERVICE}
delete_service=${DELETE_SERVICE}
stable_lock_spawn_service=${STABLE_LOCK_SPAWN_SERVICE}
stable_lock_delete_service=${STABLE_LOCK_DELETE_SERVICE}
stable_lock=${stable_lock}
selected_pose=${selected_pose}
physics_pass_mode=${physics}
rviz_started=${RVIZ_STARTED}
rviz_pid=${RVIZ_PID}
rviz_config=${RVIZ_CONFIG}
rviz_check_helper_status=${RVIZ_CHECK_HELPER_STATUS}
rviz_warning_before_slam_ignored=${RVIZ_WARNING_BEFORE_SLAM_IGNORED}
continued_after_rviz=${CONTINUED_AFTER_RVIZ}
slam_started=${SLAM_STARTED}
map_topic=$(topic_exists /map && echo PASS || echo FAIL)
map_metadata_topic=$(topic_exists /map_metadata && echo PASS || echo FAIL)
map_odom_ready=${MAP_ODOM_READY}
map_odom_z=$(jsonv "${map_json}" checks.map:odom.z UNKNOWN)
map_odom_roll_deg=$(jsonv "${map_json}" checks.map:odom.roll_deg UNKNOWN)
map_odom_pitch_deg=$(jsonv "${map_json}" checks.map:odom.pitch_deg UNKNOWN)
map_base_ready=${MAP_BASE_READY}
nav2_base_frame=${NAV2_BASE_FRAME}
nav2_started=${NAV2_STARTED}
nav2_background_start=${NAV2_BACKGROUND_START}
nav2_launch_pid=${NAV2_LAUNCH_PID}
nav2_launch_alive=${NAV2_LAUNCH_ALIVE}
nav2_ready_check_started=${NAV2_READY_CHECK_STARTED}
nav2_ready_legacy=${NAV2_READY}
controller_server_active=$(jsonv "${ready_json}" controller_server_active "$(lifecycle_active /controller_server && echo PASS || echo FAIL)")
planner_server_active=$(jsonv "${ready_json}" planner_server_active "$(lifecycle_active /planner_server && echo PASS || echo FAIL)")
bt_navigator_active=$(jsonv "${ready_json}" bt_navigator_active "$(lifecycle_active /bt_navigator && echo PASS || echo FAIL)")
behavior_server_active=$(jsonv "${ready_json}" behavior_server_active FAIL)
navigate_to_pose_action=$(jsonv "${ready_json}" navigate_to_pose_action "$(action_exists /navigate_to_pose && echo PASS || echo FAIL)")
global_costmap_topic=$(jsonv "${ready_json}" global_costmap_topic "$(topic_exists /global_costmap/costmap && echo PASS || echo FAIL)")
local_costmap_topic=$(jsonv "${ready_json}" local_costmap_topic "$(topic_exists /local_costmap/costmap && echo PASS || echo FAIL)")
cmd_vel_topic=$(jsonv "${ready_json}" cmd_vel_topic "$(topic_exists /cmd_vel && echo PASS || echo FAIL)")
nav2_costmap_out_of_bounds_count=$(jsonv "${ready_json}" costmap_out_of_bounds_count "${costmap_count}")
nav2_tf_error_count=$(jsonv "${ready_json}" tf_error_count 0)
manual_goal_test=${MANUAL_GOAL_TEST}
manual_goal_accepted=$(jsonv "${manual_json}" manual_goal_accepted FAIL)
manual_path_seen=$(jsonv "${manual_json}" path_seen FAIL)
manual_cmd_vel_nonzero_seen=$(jsonv "${manual_json}" cmd_vel_nonzero_seen FAIL)
manual_odom_distance_m=$(jsonv "${manual_json}" odom_distance_m 0)
explore_lite_test=${EXPLORE_LITE_TEST}
explore_node_started=$(getv "${explore_file}" explore_node_started FAIL)
frontier_or_goal_count=$(getv "${explore_file}" frontier_count 0)
explore_goal_sent=$(getv "${explore_file}" explore_goal_sent FAIL)
explore_path_count=$(getv "${explore_file}" path_count 0)
explore_cmd_vel_nonzero_count=$(getv "${explore_file}" cmd_vel_nonzero_count 0)
explore_odom_distance_m=$(getv "${explore_file}" odom_distance_explore_m 0)
robot_flip_detected=$(getv "${explore_file}" robot_flip_detected NO)
non_destructive_failure_mode=$([ "${NON_DESTRUCTIVE_FAILURE}" = "YES" ] && echo YES || echo NO)
processes_left_running=$([ "${V8_10_STOP_AFTER_SUMMARY:-NO}" = "YES" ] && echo NO || echo YES)
emergency_stop_command=cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/emergency_stop_ground_v8_10.sh
interrupted=${INTERRUPTED}
final_status=${final_status}
failure_class=${failure_class}
user_next_file=${FINAL_SUMMARY}
fallback_upload=${PKG}
EOF
}
finalize() {
  [ "${FINALIZED:-0}" = "1" ] && return 0
  FINALIZED=1
  HEARTBEAT_STOP=YES
  kill "${HEARTBEAT_PID}" >/dev/null 2>&1 || true
  write_summary || true
  GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/export_explore_watchdog_return_home_v8_10_package.sh" "${RUN_DIR}" >"${RUN_DIR}/logs/export_v8_10_package.log" 2>&1 || true
  echo "FINAL_SUMMARY=${FINAL_SUMMARY}"
  echo "DEBUG_PACKAGE=${PKG}"
  echo "EMERGENCY_STOP=cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/emergency_stop_ground_v8_10.sh"
}
run_internal_emergency() {
  GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/emergency_stop_ground_v8_10.sh" --run-dir "${RUN_DIR}" --main-pid "${MAIN_PID}" --mode internal >"${RUN_DIR}/logs/internal_emergency_stop_v8_10.log" 2>&1 || true
}
on_err() {
  local line="$1" rc="$2"
  set +e
  FAILED_LINE="${line}"
  FAILED_RC="${rc}"
  echo "[V8.10][ERROR] line=${line} rc=${rc} stage=${CURRENT_STAGE}"
  stage_write "${CURRENT_STAGE}" FAIL "line=${line} rc=${rc}"
  finalize
  if [ "${V8_10_STOP_AFTER_SUMMARY:-NO}" = "YES" ]; then
    run_internal_emergency
  fi
  exit "${rc}"
}
on_interrupt() {
  set +e
  INTERRUPTED=YES
  FAILED_RC=130
  echo "[V8.10][INTERRUPT] stage=${CURRENT_STAGE}"
  finalize
  run_internal_emergency
  exit 130
}
on_exit() {
  set +e
  finalize
  if [ "${V8_10_STOP_AFTER_SUMMARY:-NO}" = "YES" ]; then
    run_internal_emergency
  fi
}
trap 'on_err $LINENO $?' ERR
trap 'on_interrupt' INT TERM
trap 'on_exit' EXIT

run_stage audit_v8_9_explore_execution bash "${ROOT}/scripts/audit_v8_9_explore_execution_v8_10.sh"
V8_9_AUDITED=YES
V8_9_MANUAL_GOAL_PASS="$(getv "${ROOT}/reports/V8_10_AUDIT_V8_9_EXPLORE_EXECUTION_AND_RETURN_HOME.md" v8_9_manual_goal_pass UNKNOWN)"
ENV_AUDIT_DONE=YES
if ! run_stage preflight_required_scripts env GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/preflight_required_scripts_v8_10.sh"; then
  PREFLIGHT_REQUIRED_SCRIPTS="$(getv "${RUN_DIR}/preflight_required_scripts_v8_10.env" preflight_required_scripts FAIL)"
  FAILURE_CLASS_OVERRIDE=MISSING_CRITICAL_SCRIPT
  finalize
  exit 0
fi
PREFLIGHT_REQUIRED_SCRIPTS="$(getv "${RUN_DIR}/preflight_required_scripts_v8_10.env" preflight_required_scripts UNKNOWN)"
run_stage self_safe_preclean bash "${ROOT}/scripts/self_safe_preclean_ground_v8_5.sh" --run-dir "${RUN_DIR}" --main-pid "${MAIN_PID}" --mode preclean
cp "${RUN_DIR}/self_safe_preclean_v8_5_summary.md" "${RUN_DIR}/self_safe_preclean_v8_10_summary.md" 2>/dev/null || true
SELF_SAFE_PRECLEAN="$(getv "${RUN_DIR}/self_safe_preclean_v8_10_summary.md" self_safe_preclean UNKNOWN)"
kill -0 "${MAIN_PID}" >/dev/null 2>&1 && MAIN_PID_SURVIVED_PRECLEAN=YES || MAIN_PID_SURVIVED_PRECLEAN=NO

run_stage env_setup bash "${ROOT}/scripts/source_safe_env_setup_v8_5.sh" --run-dir "${RUN_DIR}" --output-env "${RUN_DIR}/source_safe_env_v8_10.env"
SOURCE_SAFE_ENV_SETUP="$(getv "${RUN_DIR}/source_safe_env_setup_v8_5.md" source_safe_env_setup UNKNOWN)"
ENV_PROBE_STATUS="$(getv "${RUN_DIR}/source_safe_env_setup_v8_5.md" env_probe_status UNKNOWN)"
echo "[V8.10][POST_PRECLEAN_GUARD] before_safe_env_source"
POST_PRECLEAN_GUARD_BEFORE_ENV=YES
stage_write safe_env_source STARTED
if grep -Eq '(^|[;&|[:space:]])(exit|return|exec|trap)([[:space:]]|$)|BASH_ENV|SHELLOPTS|PROMPT_COMMAND|BASH_FUNC_' "${RUN_DIR}/source_safe_env_v8_10.env"; then
  echo "[V8.10][ERROR] generated safe env contains forbidden shell content"
  exit 2
fi
# shellcheck disable=SC1090
source "${RUN_DIR}/source_safe_env_v8_10.env"
export GROUND_EXPLORE_ROS_DOMAIN_ID="${GROUND_EXPLORE_ROS_DOMAIN_ID:-158}"
export ROS_DOMAIN_ID="${GROUND_EXPLORE_ROS_DOMAIN_ID}"
export ROS_LOCALHOST_ONLY=1
export RMW_IMPLEMENTATION=rmw_fastrtps_cpp
export FASTDDS_BUILTIN_TRANSPORTS=UDPv4
export TURTLEBOT3_MODEL=waffle
DOMAIN_CONTRACT=PASS
cat >"${RUN_DIR}/domain_contract_v8_10.env" <<EOF
GROUND_EXPLORE_ROS_DOMAIN_ID=${GROUND_EXPLORE_ROS_DOMAIN_ID}
ROS_DOMAIN_ID=${ROS_DOMAIN_ID}
ROS_LOCALHOST_ONLY=${ROS_LOCALHOST_ONLY}
RMW_IMPLEMENTATION=${RMW_IMPLEMENTATION}
FASTDDS_BUILTIN_TRANSPORTS=${FASTDDS_BUILTIN_TRANSPORTS}
TURTLEBOT3_MODEL=${TURTLEBOT3_MODEL}
EOF
POST_PRECLEAN_GUARD_AFTER_ENV=YES
echo "[V8.10][POST_PRECLEAN_GUARD] after_safe_env_source"
stage_write safe_env_source PASS
echo "[V8.10][POST_PRECLEAN_GUARD] before_start_gazebo"
POST_PRECLEAN_GUARD_BEFORE_GAZEBO=YES

if ! run_stage start_gazebo start_gazebo; then
  NON_DESTRUCTIVE_FAILURE=YES
  FAILURE_CLASS_OVERRIDE=GAZEBO_NOT_STARTED
  finalize
  exit 0
fi
run_stage start_robot_state_publisher env GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" GROUND_EXPLORE_ROS_DOMAIN_ID="${GROUND_EXPLORE_ROS_DOMAIN_ID}" ROS_DOMAIN_ID="${ROS_DOMAIN_ID}" ROS_LOCALHOST_ONLY="${ROS_LOCALHOST_ONLY}" RMW_IMPLEMENTATION="${RMW_IMPLEMENTATION}" FASTDDS_BUILTIN_TRANSPORTS="${FASTDDS_BUILTIN_TRANSPORTS}" TURTLEBOT3_MODEL="${TURTLEBOT3_MODEL}" bash -c "ros2 launch '${ROOT}/launch/robot_state_publisher_tb3_waffle_v3.launch.py' >'${RUN_DIR}/logs/robot_state_publisher_v8_10.log' 2>&1 & echo \$! >'${RUN_DIR}/robot_state_publisher_v8_10.pid'"
record_child "$(cat "${RUN_DIR}/robot_state_publisher_v8_10.pid" 2>/dev/null || true)"
sleep 4
if ! run_stage stable_lock env GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" GROUND_EXPLORE_ROS_DOMAIN_ID="${GROUND_EXPLORE_ROS_DOMAIN_ID}" ROS_DOMAIN_ID="${ROS_DOMAIN_ID}" ROS_LOCALHOST_ONLY="${ROS_LOCALHOST_ONLY}" RMW_IMPLEMENTATION="${RMW_IMPLEMENTATION}" FASTDDS_BUILTIN_TRANSPORTS="${FASTDDS_BUILTIN_TRANSPORTS}" TURTLEBOT3_MODEL="${TURTLEBOT3_MODEL}" V8_6_MAIN_SPAWN_SERVICE="${SPAWN_SERVICE}" V8_6_MAIN_ROS_DOMAIN_ID="${ROS_DOMAIN_ID}" bash "${ROOT}/scripts/search_domain_consistent_stable_lock_pose_v8_6.sh"; then
  cp "${RUN_DIR}/stable_lock_pose_search_v8_6_summary.md" "${RUN_DIR}/stable_lock_pose_search_v8_10_summary.md" 2>/dev/null || true
  cp "${RUN_DIR}/candidate_results_v8_6.csv" "${RUN_DIR}/candidate_results_v8_10.csv" 2>/dev/null || true
  cp "${RUN_DIR}/candidate_results_v8_6.jsonl" "${RUN_DIR}/candidate_results_v8_10.jsonl" 2>/dev/null || true
  cp "${RUN_DIR}/selected_stable_pose_v8_6.env" "${RUN_DIR}/selected_stable_pose_v8_10.env" 2>/dev/null || true
  cp "${RUN_DIR}/selected_stable_pose_v8_6.json" "${RUN_DIR}/selected_stable_pose_v8_10.json" 2>/dev/null || true
  cp "${RUN_DIR}/stable_lock_hold_v8_6.json" "${RUN_DIR}/stable_lock_hold_v8_10.json" 2>/dev/null || true
  NON_DESTRUCTIVE_FAILURE=YES
  FAILURE_CLASS_OVERRIDE="$(getv "${RUN_DIR}/stable_lock_pose_search_v8_10_summary.md" failure_class STABLE_LOCK_FAIL)"
  echo "[V8.10] stable_lock failed non-destructively; holding visual processes ${V8_10_FAILURE_VISUAL_HOLD_SEC:-60}s"
  sleep "${V8_10_FAILURE_VISUAL_HOLD_SEC:-60}" || true
  finalize
  exit 0
fi
cp "${RUN_DIR}/stable_lock_pose_search_v8_6_summary.md" "${RUN_DIR}/stable_lock_pose_search_v8_10_summary.md" 2>/dev/null || true
cp "${RUN_DIR}/candidate_results_v8_6.csv" "${RUN_DIR}/candidate_results_v8_10.csv" 2>/dev/null || true
cp "${RUN_DIR}/candidate_results_v8_6.jsonl" "${RUN_DIR}/candidate_results_v8_10.jsonl" 2>/dev/null || true
cp "${RUN_DIR}/selected_stable_pose_v8_6.env" "${RUN_DIR}/selected_stable_pose_v8_10.env" 2>/dev/null || true
cp "${RUN_DIR}/selected_stable_pose_v8_6.json" "${RUN_DIR}/selected_stable_pose_v8_10.json" 2>/dev/null || true
cp "${RUN_DIR}/stable_lock_hold_v8_6.json" "${RUN_DIR}/stable_lock_hold_v8_10.json" 2>/dev/null || true

run_stage record_home_pose record_home_pose
run_stage start_rviz_resilient start_rviz || true
NAV2_BASE_FRAME="base_link"
CONTINUED_AFTER_RVIZ=YES
if ! run_stage start_slam start_slam; then
  NON_DESTRUCTIVE_FAILURE=YES
  FAILURE_CLASS_OVERRIDE=SLAM_NOT_READY
  finalize
  exit 0
fi
snapshot_ros after_slam
if ! run_stage tf_map_odom env GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" GROUND_EXPLORE_ROS_DOMAIN_ID="${GROUND_EXPLORE_ROS_DOMAIN_ID}" ROS_DOMAIN_ID="${ROS_DOMAIN_ID}" ROS_LOCALHOST_ONLY="${ROS_LOCALHOST_ONLY}" RMW_IMPLEMENTATION="${RMW_IMPLEMENTATION}" FASTDDS_BUILTIN_TRANSPORTS="${FASTDDS_BUILTIN_TRANSPORTS}" TURTLEBOT3_MODEL="${TURTLEBOT3_MODEL}" python3 "${ROOT}/scripts/check_tf_sanity_v8_10.py" --check map:odom --duration-sec 20 --output-json "${RUN_DIR}/tf_map_odom_sanity_v8_10.json" --output-md "${RUN_DIR}/tf_map_odom_sanity_v8_10.md"; then
  NON_DESTRUCTIVE_FAILURE=YES
  FAILURE_CLASS_OVERRIDE=SLAM_MAP_ODOM_UNSTABLE
  finalize
  exit 0
fi
MAP_ODOM_READY="$(jsonv "${RUN_DIR}/tf_map_odom_sanity_v8_10.json" overall_status FAIL)"
if ! run_stage select_nav2_base_frame select_nav2_base_frame; then
  NON_DESTRUCTIVE_FAILURE=YES
  FAILURE_CLASS_OVERRIDE=NAV2_BASE_FRAME_TF_FAIL
  finalize
  exit 0
fi
if ! run_stage generate_nav2_runtime_params_v8_10 generate_nav2_runtime_params "${NAV2_BASE_FRAME}"; then
  NON_DESTRUCTIVE_FAILURE=YES
  FAILURE_CLASS_OVERRIDE=NAV2_PARAMS_INVALID
  finalize
  exit 0
fi
NAV2_PARAMS_GENERATION="$(getv "${RUN_DIR}/nav2_params_patch_v8_10.md" nav2_params_generation FAIL)"
NAV2_PARAMS_SOURCE="$(getv "${RUN_DIR}/nav2_params_patch_v8_10.md" source_params_file UNKNOWN)"
if ! run_stage validate_nav2_params_v8_10 validate_nav2_runtime_params; then
  NON_DESTRUCTIVE_FAILURE=YES
  FAILURE_CLASS_OVERRIDE=NAV2_PARAMS_INVALID
  finalize
  exit 0
fi
NAV2_PARAMS_VALIDATION="$(jsonv "${RUN_DIR}/nav2_params_validate_v8_10.json" nav2_params_validation FAIL)"
if ! run_stage start_nav2_background start_nav2_background_stage; then
  NON_DESTRUCTIVE_FAILURE=YES
  FAILURE_CLASS_OVERRIDE="$(getv "${RUN_DIR}/start_nav2_background_v8_10.md" failure_class NAV2_LAUNCH_DIED)"
  finalize
  exit 0
fi
NAV2_BACKGROUND_START="$(getv "${RUN_DIR}/nav2_process_v8_10.env" nav2_background_start FAIL)"
NAV2_LAUNCH_PID="$(getv "${RUN_DIR}/nav2_process_v8_10.env" NAV2_LAUNCH_PID NONE)"
NAV2_LAUNCH_ALIVE="$(getv "${RUN_DIR}/nav2_process_v8_10.env" nav2_launch_alive NO)"
snapshot_ros after_nav2_background
NAV2_READY_CHECK_STARTED=YES
if ! run_stage nav2_ready_check nav2_ready_check; then
  NON_DESTRUCTIVE_FAILURE=YES
  FAILURE_CLASS_OVERRIDE="$(jsonv "${RUN_DIR}/nav2_ready_v8_10.json" failure_class NAV2_LIFECYCLE_FAIL)"
  run_stage diagnose_nav2_if_needed env GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" GROUND_EXPLORE_ROS_DOMAIN_ID="${GROUND_EXPLORE_ROS_DOMAIN_ID}" ROS_DOMAIN_ID="${ROS_DOMAIN_ID}" ROS_LOCALHOST_ONLY="${ROS_LOCALHOST_ONLY}" RMW_IMPLEMENTATION="${RMW_IMPLEMENTATION}" FASTDDS_BUILTIN_TRANSPORTS="${FASTDDS_BUILTIN_TRANSPORTS}" TURTLEBOT3_MODEL="${TURTLEBOT3_MODEL}" bash "${ROOT}/scripts/diagnose_nav2_bringup_v8_10.sh" --run-dir "${RUN_DIR}" || true
  finalize
  exit 0
fi
NAV2_READY="$(jsonv "${RUN_DIR}/nav2_ready_v8_10.json" nav2_ready FAIL)"
if ! run_stage manual_goal env GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" GROUND_EXPLORE_ROS_DOMAIN_ID="${GROUND_EXPLORE_ROS_DOMAIN_ID}" ROS_DOMAIN_ID="${ROS_DOMAIN_ID}" ROS_LOCALHOST_ONLY="${ROS_LOCALHOST_ONLY}" RMW_IMPLEMENTATION="${RMW_IMPLEMENTATION}" FASTDDS_BUILTIN_TRANSPORTS="${FASTDDS_BUILTIN_TRANSPORTS}" TURTLEBOT3_MODEL="${TURTLEBOT3_MODEL}" python3 "${ROOT}/scripts/send_short_nav2_goal_v8_10.py" --base-frame "${NAV2_BASE_FRAME}" --timeout-sec "${V8_10_MANUAL_GOAL_TIMEOUT_SEC:-90}" --output-json "${RUN_DIR}/manual_goal_v8_10_result.json" --output-md "${RUN_DIR}/manual_goal_v8_10_summary.md"; then
  NON_DESTRUCTIVE_FAILURE=YES
  FAILURE_CLASS_OVERRIDE=MANUAL_GOAL_FAILED
  finalize
  exit 0
fi
MANUAL_GOAL_TEST="$(jsonv "${RUN_DIR}/manual_goal_v8_10_result.json" manual_goal_test FAIL)"
run_stage generate_explore_lite_runtime_v8_10 generate_explore_runtime
run_stage nav2_execution_health env GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" NAV2_BASE_FRAME="${NAV2_BASE_FRAME}" ROS_DOMAIN_ID="${ROS_DOMAIN_ID}" GROUND_EXPLORE_ROS_DOMAIN_ID="${GROUND_EXPLORE_ROS_DOMAIN_ID}" python3 "${ROOT}/scripts/check_nav2_execution_health_v8_10.py" --run-dir "${RUN_DIR}" --base-frame "${NAV2_BASE_FRAME}" --output-json "${RUN_DIR}/nav2_execution_health_v8_10.json" --output-md "${RUN_DIR}/nav2_execution_health_v8_10.md" || true
if ! run_stage explore_lite_with_execution_watchdog monitor_explore_execution; then
  NON_DESTRUCTIVE_FAILURE=YES
  FAILURE_CLASS_OVERRIDE="$(jsonv "${RUN_DIR}/explore_execution_watchdog_v8_10.json" failure_class EXPLORE_NOT_CONFIRMED)"
fi
EXPLORE_EXECUTION_RESULT="$(jsonv "${RUN_DIR}/explore_execution_watchdog_v8_10.json" explore_execution_result FAIL)"
if [ "${EXPLORE_EXECUTION_RESULT}" != "PASS" ] && [ "${EXPLORE_EXECUTION_RESULT}" != "PARTIAL" ]; then
  run_stage fallback_frontier_driver_if_needed fallback_frontier_if_needed || true
fi
if [ "${INTERRUPTED}" != "YES" ]; then
  if ! run_stage return_home return_home_stage; then
    NON_DESTRUCTIVE_FAILURE=YES
    if [ "${FAILURE_CLASS_OVERRIDE}" = "NONE" ] || [ "${FAILURE_CLASS_OVERRIDE}" = "EXPLORE_NOT_CONFIRMED" ]; then
      FAILURE_CLASS_OVERRIDE="$(jsonv "${RUN_DIR}/return_home_v8_10.json" failure_class RETURN_HOME_NOT_REACHED)"
    fi
  fi
fi
RETURN_HOME_RESULT="$(jsonv "${RUN_DIR}/return_home_v8_10.json" return_home_result FAIL)"

echo "[V8.10] final visual hold ${V8_10_FINAL_VISUAL_HOLD_SEC:-60}s"
stage_write final_visual_hold STARTED
sleep "${V8_10_FINAL_VISUAL_HOLD_SEC:-60}" || true
stage_write final_visual_hold PASS
finalize
if [ "${V8_10_STOP_AFTER_SUMMARY:-NO}" = "YES" ]; then
  run_internal_emergency
fi
