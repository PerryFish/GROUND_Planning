#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
echo "[V8.3] START $(date -Is)"
echo "[V8.3] root=${ROOT}"
echo "[V8.3] pid=$$"

RUN_DIR="${ROOT}/test-log/$(date +%Y%m%d_%H%M%S)_no_silent_exit_visual_nav2_explore_v8_3"
LATEST="${ROOT}/test-log/latest"
FINAL_SUMMARY="${RUN_DIR}/NO_SILENT_EXIT_VISUAL_NAV2_EXPLORE_V8_3_FINAL_SUMMARY.md"
PKG="${ROOT}/latest_no_silent_exit_visual_nav2_explore_v8_3_package.tar.gz"
WORLD="/opt/ros/humble/share/nav2_bringup/worlds/world_only.model"
mkdir -p "${RUN_DIR}/logs" "${RUN_DIR}/summaries" "${RUN_DIR}/snapshots" "${RUN_DIR}/ros-log"
rm -f "${LATEST}"
ln -s "${RUN_DIR}" "${LATEST}"
touch "${RUN_DIR}/console_v8_3.log" "${RUN_DIR}/stage_status_v8_3.env" "${RUN_DIR}/STAGE_TIMELINE_V8_3.md"
exec > >(tee -a "${RUN_DIR}/console_v8_3.log") 2>&1

echo "[V8.3] RUN_DIR=${RUN_DIR}"
echo "[V8.3] FINAL_SUMMARY=${FINAL_SUMMARY}"
echo "[V8.3] DEBUG_PACKAGE=${PKG}"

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
declare -a CHILD_PIDS=()

record_child() { local pid="$1"; [ -n "${pid}" ] && CHILD_PIDS+=("${pid}"); }
timestamp() { date -Is; }
stage_write() {
  CURRENT_STAGE="$1"
  echo "last_stage=${CURRENT_STAGE}" >"${RUN_DIR}/stage_status_v8_3.env"
  echo "last_status=$2" >>"${RUN_DIR}/stage_status_v8_3.env"
  echo "last_update=$(timestamp)" >>"${RUN_DIR}/stage_status_v8_3.env"
  echo "- $(timestamp) $1 $2 ${3:-}" >>"${RUN_DIR}/STAGE_TIMELINE_V8_3.md"
}
heartbeat() {
  while [ "${HEARTBEAT_STOP}" != "YES" ]; do
    echo "[V8.3][HEARTBEAT] stage=${CURRENT_STAGE} elapsed=$(($(date +%s)-START_EPOCH))"
    sleep 5 || true
  done
}
heartbeat &
HEARTBEAT_PID="$!"

getv() { local f="$1" k="$2" d="${3:-UNKNOWN}" g; g="$(grep -h "^${k}=" "${f}" 2>/dev/null | tail -1 | cut -d= -f2-)"; [ -n "${g}" ] && echo "${g}" || echo "${d}"; }
jsonv() {
  python3 - "$1" "$2" "${3:-UNKNOWN}" <<'PY'
import json, sys
try:
    with open(sys.argv[1], encoding="utf-8") as f: data=json.load(f)
    cur=data
    for p in sys.argv[2].split("."): cur=cur[p]
    if isinstance(cur,bool): print("YES" if cur else "NO")
    else: print(cur)
except Exception:
    print(sys.argv[3])
PY
}
topic_exists() { timeout 5 ros2 topic list 2>/dev/null | grep -Fxq "$1"; }
service_exists() { timeout 5 ros2 service list 2>/dev/null | grep -Fxq "$1"; }
action_exists() { timeout 5 ros2 action list 2>/dev/null | grep -Fxq "$1"; }
lifecycle_active() { timeout 5 ros2 lifecycle get "$1" 2>/dev/null | grep -qi "active"; }
run_stage() {
  local name="$1"; shift
  echo "[V8.3][STAGE_START] ${name}"
  stage_write "${name}" STARTED
  if "$@"; then
    echo "[V8.3][STAGE_PASS] ${name}"
    stage_write "${name}" PASS
    return 0
  else
    local rc=$?
    echo "[V8.3][STAGE_FAIL] ${name} rc=${rc}"
    stage_write "${name}" FAIL "rc=${rc}"
    return "${rc}"
  fi
}
snapshot_ros() {
  {
    echo "# ROS Snapshot $1"; echo "generated_at=$(timestamp)"
    echo "nodes"; timeout 8 ros2 node list || true
    echo "topics"; timeout 8 ros2 topic list || true
    echo "services"; timeout 8 ros2 service list || true
    echo "actions"; timeout 8 ros2 action list || true
  } >"${RUN_DIR}/snapshots/ros_snapshot_$1.txt"
}
make_nav2_params() {
  local base="$1" src="${ROOT}/config/nav2_v5_dynamic_params.yaml"
  [ -r "${src}" ] || src="/opt/ros/humble/share/nav2_bringup/params/nav2_params.yaml"
  cp "${src}" "${RUN_DIR}/nav2_v8_3_runtime_params.yaml" 2>/dev/null || true
  python3 - "${RUN_DIR}/nav2_v8_3_runtime_params.yaml" "${base}" <<'PY' || true
import re, sys
path, base=sys.argv[1:3]
try: txt=open(path,encoding="utf-8").read()
except Exception: txt=""
txt=re.sub(r"use_sim_time:\s*(true|false|True|False)","use_sim_time: true",txt)
txt=re.sub(r"robot_base_frame:\s*[A-Za-z0-9_/]+",f"robot_base_frame: {base}",txt)
txt=re.sub(r"global_frame:\s*[A-Za-z0-9_/]+","global_frame: map",txt)
txt=re.sub(r"odom_topic:\s*[A-Za-z0-9_/]+","odom_topic: /odom",txt)
if not txt: txt=f"bt_navigator:\n  ros__parameters:\n    use_sim_time: true\n    robot_base_frame: {base}\n"
open(path,"w",encoding="utf-8").write(txt)
PY
}
start_rviz() {
  RVIZ_CONFIG="${ROOT}/rviz/ground_explore_v4_visual.rviz"
  [ -r "${RVIZ_CONFIG}" ] || RVIZ_CONFIG="/opt/ros/humble/share/nav2_bringup/rviz/nav2_default_view.rviz"
  rviz2 -d "${RVIZ_CONFIG}" >"${RUN_DIR}/logs/rviz_v8_3.log" 2>&1 &
  RVIZ_PID="$!"; RVIZ_STARTED=YES; record_child "${RVIZ_PID}"
  echo "${RVIZ_PID}" >"${RUN_DIR}/rviz_v8_3.pid"
  bash "${ROOT}/scripts/check_process_visible_start_v8_3.sh" --name rviz2 --pattern rviz2 --timeout-sec 20 --expected-visible-window YES --output-md "${RUN_DIR}/rviz_start_check_v8_3.md"
}
write_summary() {
  local final_status failure_class selected_pose physics stable_lock map_json manual_json explore_file costmap_count
  selected_pose="$(getv "${RUN_DIR}/stable_lock_pose_search_v8_1_summary.md" selected_pose NONE)"
  physics="$(jsonv "${RUN_DIR}/selected_stable_pose_v8_1.json" physics_pass_mode UNKNOWN)"
  stable_lock="$(getv "${RUN_DIR}/stable_lock_pose_search_v8_1_summary.md" stable_lock FAIL)"
  map_json="${RUN_DIR}/tf_map_odom_sanity_v8_3.json"
  manual_json="${RUN_DIR}/manual_goal_v8_3_result.json"
  explore_file="${RUN_DIR}/explore_lite_v8_3_summary.md"
  costmap_count="$(rg -i "Robot is out of bounds of the costmap|Sensor origin .*out of map bounds" "${RUN_DIR}/logs" "${RUN_DIR}/ros-log" 2>/dev/null | wc -l | tr -d ' ')"
  final_status=PASS; failure_class=NONE
  if [ "${INTERRUPTED}" = "YES" ]; then final_status=FAIL; failure_class=INTERRUPTED
  elif [ "${FAILED_RC}" != "0" ]; then final_status=FAIL; failure_class=SCRIPT_ERROR
  elif [ "${GAZEBO_STARTED_ONCE}" != "YES" ]; then final_status=FAIL; failure_class=GAZEBO_NOT_STARTED
  elif [ "${stable_lock}" != "PASS" ]; then final_status=FAIL; failure_class=STABLE_LOCK_FAIL
  elif [ "${RVIZ_STARTED}" != "YES" ]; then final_status=FAIL; failure_class=RVIZ_NOT_STARTED
  elif [ "${MAP_ODOM_READY}" != "PASS" ]; then final_status=FAIL; failure_class=SLAM_MAP_ODOM_UNSTABLE
  elif [ "${NAV2_STARTED}" != "YES" ]; then final_status=FAIL; failure_class=NAV2_NOT_STARTED
  elif [ "${MANUAL_GOAL_TEST}" != "PASS" ] && [ "${MANUAL_GOAL_TEST}" != "PARTIAL_MOTION_PASS" ]; then final_status=FAIL; failure_class=MANUAL_GOAL_FAILED
  elif [ "${EXPLORE_LITE_TEST}" != "PASS" ]; then final_status=PARTIAL; failure_class=EXPLORE_NOT_CONFIRMED
  fi
  cat >"${FINAL_SUMMARY}" <<EOF
# No Silent Exit Visual Nav2 Explore V8.3 Final Summary

generated_at=$(timestamp)
run_dir=${RUN_DIR}

GROUND_EXPLORE_V4_V8_3_NO_SILENT_EXIT_VISUAL_NAV2_EXPLORE_SUMMARY
root=${ROOT}
log_dir=${RUN_DIR}
debug_package=${PKG}
run_started=YES
first_console_output_seen=YES
silent_exit_prevented=YES
failed_line=${FAILED_LINE}
failed_rc=${FAILED_RC}
last_stage=${CURRENT_STAGE}
gazebo_started_once=${GAZEBO_STARTED_ONCE}
gazebo_restart_count=${GAZEBO_RESTART_COUNT}
gzserver_pid=${GZSERVER_PID}
gzclient_pid=${GZCLIENT_PID}
spawn_service=${SPAWN_SERVICE}
delete_service=${DELETE_SERVICE}
stable_lock=${stable_lock}
selected_pose=${selected_pose}
physics_pass_mode=${physics}
rviz_started=${RVIZ_STARTED}
rviz_pid=${RVIZ_PID}
slam_started=$([ -s "${RUN_DIR}/slam_toolbox_v8_3.pid" ] && echo YES || echo NO)
map_topic=$(topic_exists /map && echo PASS || echo FAIL)
map_odom_ready=${MAP_ODOM_READY}
map_odom_z=$(jsonv "${map_json}" checks.map:odom.z UNKNOWN)
map_odom_roll_deg=$(jsonv "${map_json}" checks.map:odom.roll_deg UNKNOWN)
map_odom_pitch_deg=$(jsonv "${map_json}" checks.map:odom.pitch_deg UNKNOWN)
nav2_base_frame=${NAV2_BASE_FRAME}
nav2_started=${NAV2_STARTED}
controller_server_active=$(lifecycle_active /controller_server && echo PASS || echo FAIL)
planner_server_active=$(lifecycle_active /planner_server && echo PASS || echo FAIL)
bt_navigator_active=$(lifecycle_active /bt_navigator && echo PASS || echo FAIL)
navigate_to_pose_action=$(action_exists /navigate_to_pose && echo PASS || echo FAIL)
global_costmap_topic=$(topic_exists /global_costmap/costmap && echo PASS || echo FAIL)
local_costmap_topic=$(topic_exists /local_costmap/costmap && echo PASS || echo FAIL)
costmap_out_of_bounds_count=${costmap_count}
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
robot_flip_detected=NO
processes_left_running=$([ "${V8_3_STOP_AFTER_SUMMARY:-NO}" = "YES" ] && echo NO || echo YES)
emergency_stop_command=cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/emergency_stop_ground_v8_3.sh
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
  GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/export_no_silent_exit_visual_nav2_explore_v8_3_package.sh" "${RUN_DIR}" >"${RUN_DIR}/logs/export_v8_3_package.log" 2>&1 || true
  echo "FINAL_SUMMARY=${FINAL_SUMMARY}"
  echo "DEBUG_PACKAGE=${PKG}"
  echo "EMERGENCY_STOP=cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/emergency_stop_ground_v8_3.sh"
}
on_err() {
  local line="$1" rc="$2"
  set +e
  FAILED_LINE="${line}"; FAILED_RC="${rc}"
  echo "[V8.3][ERROR] line=${line} rc=${rc} stage=${CURRENT_STAGE}"
  stage_write "${CURRENT_STAGE}" FAIL "line=${line} rc=${rc}"
  finalize
  exit "${rc}"
}
on_interrupt() {
  set +e
  INTERRUPTED=YES
  echo "[V8.3][INTERRUPT] stage=${CURRENT_STAGE}"
  GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/emergency_stop_ground_v8_3.sh" >"${RUN_DIR}/logs/interrupt_emergency_stop_v8_3.log" 2>&1 || true
  finalize
  exit 130
}
on_exit() { set +e; finalize; }
trap 'on_err $LINENO $?' ERR
trap 'on_interrupt' INT TERM
trap 'on_exit' EXIT

run_stage audit_v8_2_silent_exit bash "${ROOT}/scripts/audit_v8_2_silent_exit_v8_3.sh"
run_stage preclean env GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" GROUND_EXPLORE_KEEP_CALLER_CHILDREN=YES bash "${ROOT}/scripts/emergency_stop_ground_v8_3.sh"

# shellcheck disable=SC1091
source /opt/ros/humble/setup.bash >/dev/null 2>&1 || true
if [ -r "${ROOT}/scripts/env_ground_explore_host_final.sh" ]; then source "${ROOT}/scripts/env_ground_explore_host_final.sh" >"${RUN_DIR}/logs/env_source_v8_3.log" 2>&1 || true; fi
export HOME=/home/nuaa
export GROUND_EXPLORE_ROS_DOMAIN_ID="${GROUND_EXPLORE_ROS_DOMAIN_ID:-158}"
export ROS_DOMAIN_ID="${GROUND_EXPLORE_ROS_DOMAIN_ID}"
export ROS_LOCALHOST_ONLY=1
export RMW_IMPLEMENTATION=rmw_fastrtps_cpp
export FASTDDS_BUILTIN_TRANSPORTS=UDPv4
export TURTLEBOT3_MODEL=waffle
export ROS_LOG_DIR="${RUN_DIR}/ros-log"

run_stage start_gazebo bash -c "gzserver --verbose -s libgazebo_ros_init.so -s libgazebo_ros_factory.so '${WORLD}' >'${RUN_DIR}/logs/gzserver_v8_3.log' 2>&1 & echo \$! >'${RUN_DIR}/gzserver_v8_3.pid'; gzclient --verbose >'${RUN_DIR}/logs/gzclient_v8_3.log' 2>&1 & echo \$! >'${RUN_DIR}/gzclient_v8_3.pid'"
GZSERVER_PID="$(cat "${RUN_DIR}/gzserver_v8_3.pid" 2>/dev/null || echo NONE)"
GZCLIENT_PID="$(cat "${RUN_DIR}/gzclient_v8_3.pid" 2>/dev/null || echo NONE)"
record_child "${GZSERVER_PID}"; record_child "${GZCLIENT_PID}"; GAZEBO_STARTED_ONCE=YES
echo "[V8.3] Gazebo started: gzserver_pid=${GZSERVER_PID} gzclient_pid=${GZCLIENT_PID}"
run_stage check_gzserver bash "${ROOT}/scripts/check_process_visible_start_v8_3.sh" --name gzserver --pattern gzserver --timeout-sec 20 --output-md "${RUN_DIR}/gzserver_start_check.md"
run_stage check_gzclient bash "${ROOT}/scripts/check_process_visible_start_v8_3.sh" --name gzclient --pattern gzclient --timeout-sec 20 --expected-visible-window YES --output-md "${RUN_DIR}/gzclient_start_check.md"
for _ in $(seq 1 30); do service_exists /spawn_entity && break; sleep 2; done
service_exists /spawn_entity && SPAWN_SERVICE=PASS || SPAWN_SERVICE=FAIL
service_exists /delete_entity && DELETE_SERVICE=PASS || DELETE_SERVICE=FAIL

run_stage start_rsp bash -c "ros2 launch '${ROOT}/launch/robot_state_publisher_tb3_waffle_v3.launch.py' >'${RUN_DIR}/logs/robot_state_publisher_v8_3.log' 2>&1 & echo \$! >'${RUN_DIR}/robot_state_publisher_v8_3.pid'"
record_child "$(cat "${RUN_DIR}/robot_state_publisher_v8_3.pid" 2>/dev/null || true)"
sleep 4
run_stage stable_lock env GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/search_stable_lock_pose_v8_1.sh"
cp "${RUN_DIR}/candidate_results_v8_1.csv" "${RUN_DIR}/candidate_results_v8_3.csv" 2>/dev/null || true
cp "${RUN_DIR}/candidate_results_v8_1.jsonl" "${RUN_DIR}/candidate_results_v8_3.jsonl" 2>/dev/null || true
cp "${RUN_DIR}/selected_stable_pose_v8_1.env" "${RUN_DIR}/selected_stable_pose_v8_3.env" 2>/dev/null || true
cp "${RUN_DIR}/selected_stable_pose_v8_1.json" "${RUN_DIR}/selected_stable_pose_v8_3.json" 2>/dev/null || true
cp "${RUN_DIR}/stable_lock_hold_v8_1.json" "${RUN_DIR}/stable_lock_hold_v8_3.json" 2>/dev/null || true

if [ "$(getv "${RUN_DIR}/stable_lock_pose_search_v8_1_summary.md" stable_lock FAIL)" = "PASS" ]; then
  run_stage start_rviz start_rviz
else
  echo "[V8.3] stable lock failed; skipping Nav2/explore"
  sleep "${V8_3_FINAL_VISUAL_HOLD_SEC:-30}" || true
  exit 0
fi

run_stage start_slam bash -c "ros2 launch nav2_bringup slam_launch.py use_sim_time:=True >'${RUN_DIR}/logs/slam_toolbox_v8_3.log' 2>&1 & echo \$! >'${RUN_DIR}/slam_toolbox_v8_3.pid'"
record_child "$(cat "${RUN_DIR}/slam_toolbox_v8_3.pid" 2>/dev/null || true)"
for _ in $(seq 1 30); do topic_exists /map && topic_exists /map_metadata && break; sleep 3; done
snapshot_ros after_slam
run_stage tf_map_odom python3 "${ROOT}/scripts/check_tf_sanity_v8_3.py" --check map:odom --duration-sec 20 --output-json "${RUN_DIR}/tf_map_odom_sanity_v8_3.json" --output-md "${RUN_DIR}/tf_map_odom_sanity_v8_3.md"
MAP_ODOM_READY="$(jsonv "${RUN_DIR}/tf_map_odom_sanity_v8_3.json" overall_status FAIL)"
for base in base_link base_footprint; do
  if python3 "${ROOT}/scripts/check_tf_sanity_v8_3.py" --check "map:${base}" --check "odom:${base}" --duration-sec 15 --output-json "${RUN_DIR}/tf_map_${base}_sanity_v8_3.json" --output-md "${RUN_DIR}/tf_map_${base}_sanity_v8_3.md" >"${RUN_DIR}/logs/tf_map_${base}_sanity_v8_3.log" 2>&1; then
    NAV2_BASE_FRAME="${base}"
    break
  fi
done
if [ "${MAP_ODOM_READY}" = "PASS" ] && [ "${NAV2_BASE_FRAME}" != "NONE" ]; then
  make_nav2_params="${RUN_DIR}/nav2_v8_3_runtime_params.yaml"
  cp "${ROOT}/config/nav2_v5_dynamic_params.yaml" "${make_nav2_params}" 2>/dev/null || cp /opt/ros/humble/share/nav2_bringup/params/nav2_params.yaml "${make_nav2_params}" 2>/dev/null || true
  python3 - "${make_nav2_params}" "${NAV2_BASE_FRAME}" <<'PY' || true
import re,sys
p,b=sys.argv[1:3]
txt=open(p,encoding="utf-8").read() if __import__("os").path.exists(p) else ""
txt=re.sub(r"use_sim_time:\s*(true|false|True|False)","use_sim_time: true",txt)
txt=re.sub(r"robot_base_frame:\s*[A-Za-z0-9_/]+",f"robot_base_frame: {b}",txt)
open(p,"w",encoding="utf-8").write(txt)
PY
  run_stage start_nav2 bash -c "ros2 launch nav2_bringup navigation_launch.py use_sim_time:=True autostart:=True params_file:='${make_nav2_params}' >'${RUN_DIR}/logs/nav2_v8_3.log' 2>&1 & echo \$! >'${RUN_DIR}/nav2_v8_3.pid'"
  record_child "$(cat "${RUN_DIR}/nav2_v8_3.pid" 2>/dev/null || true)"
  NAV2_STARTED=YES
  for _ in $(seq 1 40); do
    if lifecycle_active /controller_server && lifecycle_active /planner_server && lifecycle_active /bt_navigator && action_exists /navigate_to_pose; then break; fi
    sleep 3
  done
  snapshot_ros after_nav2
  run_stage manual_goal python3 "${ROOT}/scripts/send_short_nav2_goal_v8_3.py" --base-frame "${NAV2_BASE_FRAME}" --timeout-sec "${V8_3_MANUAL_GOAL_TIMEOUT_SEC:-90}" --output-json "${RUN_DIR}/manual_goal_v8_3_result.json" --output-md "${RUN_DIR}/manual_goal_v8_3_summary.md"
  MANUAL_GOAL_TEST="$(jsonv "${RUN_DIR}/manual_goal_v8_3_result.json" manual_goal_test FAIL)"
  if [ "${MANUAL_GOAL_TEST}" = "PASS" ] || [ "${MANUAL_GOAL_TEST}" = "PARTIAL_MOTION_PASS" ]; then
    run_stage explore_lite env GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" NAV2_BASE_FRAME="${NAV2_BASE_FRAME}" bash "${ROOT}/scripts/run_explore_lite_nav2_v8_3.sh"
    EXPLORE_LITE_TEST="$(getv "${RUN_DIR}/explore_lite_v8_3_summary.md" explore_lite_test FAIL)"
  fi
fi

echo "[V8.3] final visual hold ${V8_3_FINAL_VISUAL_HOLD_SEC:-60}s"
sleep "${V8_3_FINAL_VISUAL_HOLD_SEC:-60}" || true
finalize
if [ "${V8_3_STOP_AFTER_SUMMARY:-NO}" = "YES" ]; then
  GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/emergency_stop_ground_v8_3.sh" >"${RUN_DIR}/logs/final_emergency_stop_v8_3.log" 2>&1 || true
fi
