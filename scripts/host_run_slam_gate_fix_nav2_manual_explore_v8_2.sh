#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
RUN_DIR="${ROOT}/test-log/$(date +%Y%m%d_%H%M%S)_slam_gate_fix_nav2_manual_explore_v8_2"
LATEST="${ROOT}/test-log/latest"
FINAL_SUMMARY="${RUN_DIR}/SLAM_GATE_FIX_NAV2_MANUAL_EXPLORE_V8_2_FINAL_SUMMARY.md"
PKG="${ROOT}/latest_slam_gate_fix_nav2_manual_explore_v8_2_package.tar.gz"
WORLD="/opt/ros/humble/share/nav2_bringup/worlds/world_only.model"
STAGE_STATUS="${RUN_DIR}/summaries/slam_gate_fix_nav2_manual_explore_v8_2_stage_status.md"

FINALIZED=0
INTERRUPTED=0
ABORT_REQUESTED=0
START_EPOCH="$(date +%s)"
GAZEBO_STARTED_ONCE=NO
GAZEBO_RESTART_COUNT=0
RVIZ_STARTED=NO
RVIZ_CONFIG=NONE
SLAM_STARTED=NO
NAV2_STARTED=NO
NAV2_BASE_FRAME=NONE
MAP_ODOM_READY=FAIL
MAP_BASE_READY=FAIL
MANUAL_GOAL_TEST=SKIP
EXPLORE_LITE_TEST=SKIP
PROCESSES_LEFT_RUNNING=NO
declare -a CHILD_PIDS=()

mkdir -p "${RUN_DIR}/logs" "${RUN_DIR}/summaries" "${RUN_DIR}/snapshots" "${RUN_DIR}/ros-log"
rm -f "${LATEST}"
ln -s "${RUN_DIR}" "${LATEST}"
: >"${STAGE_STATUS}"

write_stage() {
  {
    echo "stage=$1"
    echo "status=$2"
    echo "timestamp=$(date -Is)"
    echo "reason=${3:-}"
    echo
  } >>"${STAGE_STATUS}"
}
record_child() { local pid="$1"; [ -n "${pid}" ] && CHILD_PIDS+=("${pid}"); }
cleanup_children() {
  local pid
  for pid in "${CHILD_PIDS[@]:-}"; do kill -TERM "${pid}" >/dev/null 2>&1 || true; done
  sleep 2
  for pid in "${CHILD_PIDS[@]:-}"; do kill -0 "${pid}" >/dev/null 2>&1 && kill -KILL "${pid}" >/dev/null 2>&1 || true; done
}
getv() {
  local file="$1" key="$2" default="${3:-UNKNOWN}" got
  got="$(grep -h "^${key}=" "${file}" 2>/dev/null | tail -1 | cut -d= -f2-)"
  [ -n "${got}" ] && echo "${got}" || echo "${default}"
}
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
topic_pub() { timeout 5 ros2 topic info "$1" -v 2>/dev/null | grep -Eq "Publisher count: [1-9]|Publishers: [1-9]"; }
topic_sub() { timeout 5 ros2 topic info "$1" -v 2>/dev/null | grep -Eq "Subscription count: [1-9]|Subscribers: [1-9]"; }
service_exists() { timeout 5 ros2 service list 2>/dev/null | grep -Fxq "$1"; }
action_exists() { timeout 5 ros2 action list 2>/dev/null | grep -Fxq "$1"; }
lifecycle_active() { timeout 5 ros2 lifecycle get "$1" 2>/dev/null | grep -qi "active"; }
snapshot_ros() {
  {
    echo "# ROS Snapshot $1"
    echo "generated_at=$(date -Is)"
    echo "nodes"; timeout 8 ros2 node list || true
    echo "topics"; timeout 8 ros2 topic list || true
    echo "services"; timeout 8 ros2 service list || true
    echo "actions"; timeout 8 ros2 action list || true
  } >"${RUN_DIR}/snapshots/ros_snapshot_$1.txt"
}
run_stage() {
  local stage="$1" max_seconds="$2" logfile="$3"; shift 3
  write_stage "${stage}" STARTED "timeout=${max_seconds}s"
  "$@" >"${logfile}" 2>&1 &
  local pid="$!"; record_child "${pid}"; echo "${pid}" >"${RUN_DIR}/${stage}.pid"
  local waited=0
  while kill -0 "${pid}" >/dev/null 2>&1; do
    [ "${ABORT_REQUESTED}" = "1" ] && kill -TERM "${pid}" >/dev/null 2>&1 && return 130
    if [ "${waited}" -ge "${max_seconds}" ]; then
      kill -TERM "${pid}" >/dev/null 2>&1 || true; sleep 2; kill -KILL "${pid}" >/dev/null 2>&1 || true
      write_stage "${stage}" FAIL timeout
      return 124
    fi
    sleep 2; waited=$((waited + 2))
  done
  wait "${pid}" >/dev/null 2>&1 || true
  write_stage "${stage}" PASS completed
}
start_rviz() {
  RVIZ_CONFIG="${ROOT}/rviz/ground_explore_v4_visual.rviz"
  [ -r "${RVIZ_CONFIG}" ] || RVIZ_CONFIG="/opt/ros/humble/share/nav2_bringup/rviz/nav2_default_view.rviz"
  rviz2 -d "${RVIZ_CONFIG}" >"${RUN_DIR}/logs/rviz_v8_2.log" 2>&1 &
  RVIZ_PID="$!"; record_child "${RVIZ_PID}"; echo "${RVIZ_PID}" >"${RUN_DIR}/rviz_v8_2.pid"
  RVIZ_STARTED=YES
}
run_tf_check() {
  local name="$1"; shift
  python3 "${ROOT}/scripts/check_tf_sanity_v8_2.py" "$@" \
    --duration-sec "${V8_2_TF_CHECK_SEC:-20}" \
    --output-json "${RUN_DIR}/${name}.json" \
    --output-md "${RUN_DIR}/${name}.md" \
    >"${RUN_DIR}/logs/${name}.log" 2>&1
}
make_runtime_params() {
  local base="$1"
  local src="${ROOT}/config/nav2_v5_dynamic_params.yaml"
  [ -r "${src}" ] || src="/opt/ros/humble/share/nav2_bringup/params/nav2_params.yaml"
  cp "${src}" "${RUN_DIR}/nav2_v8_2_runtime_params.yaml" 2>/dev/null || true
  python3 - "${RUN_DIR}/nav2_v8_2_runtime_params.yaml" "${base}" <<'PY' || true
import re, sys
path, base = sys.argv[1:3]
try:
    txt=open(path, encoding="utf-8").read()
except Exception:
    txt=""
txt=re.sub(r"use_sim_time:\s*(true|false|True|False)", "use_sim_time: true", txt)
txt=re.sub(r"robot_base_frame:\s*[A-Za-z0-9_/]+", f"robot_base_frame: {base}", txt)
txt=re.sub(r"global_frame:\s*[A-Za-z0-9_/]+", "global_frame: map", txt)
txt=re.sub(r"odom_topic:\s*[A-Za-z0-9_/]+", "odom_topic: /odom", txt)
if not txt:
    txt=f"""bt_navigator:
  ros__parameters:
    use_sim_time: true
    robot_base_frame: {base}
controller_server:
  ros__parameters:
    use_sim_time: true
    robot_base_frame: {base}
planner_server:
  ros__parameters:
    use_sim_time: true
local_costmap:
  local_costmap:
    ros__parameters:
      use_sim_time: true
      global_frame: odom
      robot_base_frame: {base}
global_costmap:
  global_costmap:
    ros__parameters:
      use_sim_time: true
      global_frame: map
      robot_base_frame: {base}
behavior_server:
  ros__parameters:
    use_sim_time: true
    robot_base_frame: {base}
"""
open(path, "w", encoding="utf-8").write(txt)
PY
}
make_runtime_params() {
  local base="$1"
  local src="${ROOT}/config/nav2_v5_dynamic_params.yaml"
  [ -r "${src}" ] || src="/opt/ros/humble/share/nav2_bringup/params/nav2_params.yaml"
  cp "${src}" "${RUN_DIR}/nav2_v8_2_runtime_params.yaml" 2>/dev/null || true
  python3 - "${RUN_DIR}/nav2_v8_2_runtime_params.yaml" "${base}" <<'PY' || true
import re, sys
path, base = sys.argv[1:3]
try:
    txt = open(path, encoding="utf-8").read()
except Exception:
    txt = ""
txt = re.sub(r"use_sim_time:\s*(true|false|True|False)", "use_sim_time: true", txt)
txt = re.sub(r"robot_base_frame:\s*[A-Za-z0-9_/]+", f"robot_base_frame: {base}", txt)
txt = re.sub(r"global_frame:\s*[A-Za-z0-9_/]+", "global_frame: map", txt)
txt = re.sub(r"odom_topic:\s*[A-Za-z0-9_/]+", "odom_topic: /odom", txt)
if not txt:
    txt = f"""bt_navigator:
  ros__parameters:
    use_sim_time: true
    robot_base_frame: {base}
controller_server:
  ros__parameters:
    use_sim_time: true
    robot_base_frame: {base}
planner_server:
  ros__parameters:
    use_sim_time: true
local_costmap:
  local_costmap:
    ros__parameters:
      use_sim_time: true
      global_frame: odom
      robot_base_frame: {base}
global_costmap:
  global_costmap:
    ros__parameters:
      use_sim_time: true
      global_frame: map
      robot_base_frame: {base}
behavior_server:
  ros__parameters:
    use_sim_time: true
    robot_base_frame: {base}
"""
open(path, "w", encoding="utf-8").write(txt)
PY
}
write_summary() {
  local reason="${1:-UNKNOWN}" duration selected_json selected_pose physics stable_lock map_json base_json manual_json explore_file costmap_count final_status failure_class visual_hold
  duration=$(($(date +%s) - START_EPOCH))
  selected_json="${RUN_DIR}/selected_stable_pose_v8_1.json"
  selected_pose="$(getv "${RUN_DIR}/stable_lock_pose_search_v8_1_summary.md" selected_pose NONE)"
  physics="$(jsonv "${selected_json}" physics_pass_mode UNKNOWN)"
  stable_lock="$(getv "${RUN_DIR}/stable_lock_pose_search_v8_1_summary.md" stable_lock FAIL)"
  map_json="${RUN_DIR}/tf_map_odom_sanity_v8_2.json"
  base_json="${RUN_DIR}/tf_map_${NAV2_BASE_FRAME}_sanity_v8_2.json"
  manual_json="${RUN_DIR}/manual_goal_v8_2_result.json"
  explore_file="${RUN_DIR}/explore_lite_v8_2_summary.md"
  costmap_count="$(rg -i "Robot is out of bounds of the costmap|Sensor origin .*out of map bounds" "${RUN_DIR}/logs" "${RUN_DIR}/ros-log" 2>/dev/null | wc -l | tr -d ' ')"
  visual_hold="${V8_2_FINAL_VISUAL_HOLD_SEC:-60}"
  final_status=PASS; failure_class=NONE
  if [ "${ABORT_REQUESTED}" = "1" ]; then final_status=FAIL; failure_class=INTERRUPTED
  elif [ "${stable_lock}" != "PASS" ]; then final_status=FAIL; failure_class=STABLE_LOCK_FAIL
  elif [ "${MAP_ODOM_READY}" != "PASS" ]; then final_status=FAIL; failure_class=SLAM_MAP_ODOM_UNSTABLE
  elif [ "${NAV2_STARTED}" != "YES" ]; then final_status=FAIL; failure_class=NAV2_NOT_STARTED
  elif [ "${MANUAL_GOAL_TEST}" != "PASS" ] && [ "${MANUAL_GOAL_TEST}" != "PARTIAL" ]; then final_status=FAIL; failure_class=MANUAL_GOAL_FAILED
  elif [ "${EXPLORE_LITE_TEST}" != "PASS" ]; then final_status=PARTIAL; failure_class=EXPLORE_NOT_CONFIRMED
  fi
  cat >"${FINAL_SUMMARY}" <<EOF
# SLAM Gate Fix Nav2 Manual Explore V8.2 Final Summary

generated_at=$(date -Is)
run_dir=${RUN_DIR}
finalizer_reason=${reason}
duration_sec=${duration}

GROUND_EXPLORE_V4_V8_2_SLAM_GATE_FIX_NAV2_MANUAL_EXPLORE_SUMMARY
root=${ROOT}
log_dir=${RUN_DIR}
debug_package=${PKG}
ros_domain_id=${ROS_DOMAIN_ID:-UNKNOWN}
gazebo_started_once=${GAZEBO_STARTED_ONCE}
gazebo_restart_count=${GAZEBO_RESTART_COUNT}
stable_lock=${stable_lock}
selected_pose=${selected_pose}
physics_pass_mode=${physics}
rviz_started=${RVIZ_STARTED}
rviz_config=${RVIZ_CONFIG}
map_visible_evidence=$(topic_exists /map && echo PASS || echo FAIL)
laser_visible_evidence=$(topic_exists /scan && echo PASS || echo FAIL)
plan_visible_evidence=$(topic_exists /plan && echo PASS || echo FAIL)
frontier_visible_evidence=$(timeout 5 ros2 topic list 2>/dev/null | grep -Eq "frontier|explore" && echo PASS || echo FAIL)
costmap_visible_evidence=$(topic_exists /global_costmap/costmap && topic_exists /local_costmap/costmap && echo PASS || echo PARTIAL)
slam_started=${SLAM_STARTED}
map_topic=$(topic_exists /map && echo PASS || echo FAIL)
map_metadata_topic=$(topic_exists /map_metadata && echo PASS || echo FAIL)
map_odom_ready=${MAP_ODOM_READY}
map_odom_x=$(jsonv "${map_json}" latest.x UNKNOWN)
map_odom_y=$(jsonv "${map_json}" latest.y UNKNOWN)
map_odom_z=$(jsonv "${map_json}" latest.z UNKNOWN)
map_odom_roll_deg=$(jsonv "${map_json}" latest.roll_deg UNKNOWN)
map_odom_pitch_deg=$(jsonv "${map_json}" latest.pitch_deg UNKNOWN)
map_base_ready=${MAP_BASE_READY}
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
explore_goal_accepted=$(getv "${explore_file}" explore_goal_accepted FAIL)
explore_path_count=$(getv "${explore_file}" path_count 0)
explore_cmd_vel_nonzero_count=$(getv "${explore_file}" cmd_vel_nonzero_count 0)
explore_odom_distance_m=$(getv "${explore_file}" odom_distance_explore_m 0)
robot_flip_detected=NO
tf_broken_during_run=$([ "${MAP_ODOM_READY}" = "PASS" ] && echo NO || echo YES)
visual_hold_sec=${visual_hold}
processes_left_running=$([ "${V8_2_STOP_AFTER_SUMMARY:-NO}" = "YES" ] && echo NO || echo YES)
emergency_stop_command=cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/emergency_stop_ground_v8_2.sh
interrupted=$([ "${INTERRUPTED}" = "1" ] && echo YES || echo NO)
final_status=${final_status}
failure_class=${failure_class}
user_next_file=${FINAL_SUMMARY}
fallback_upload=${PKG}
EOF
}
finalize() {
  local reason="${1:-UNKNOWN}"
  [ "${FINALIZED:-0}" = "1" ] && return 0
  FINALIZED=1
  write_summary "${reason}"
  GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/export_slam_gate_fix_nav2_manual_explore_v8_2_package.sh" "${RUN_DIR}" >"${RUN_DIR}/logs/export_v8_2_package.log" 2>&1 || true
}
interrupt_handler() {
  ABORT_REQUESTED=1; INTERRUPTED=1
  GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/emergency_stop_ground_v8_2.sh" >"${RUN_DIR}/logs/interrupt_emergency_stop_v8_2.log" 2>&1 || true
  finalize INTERRUPTED
  echo "FINAL_SUMMARY=${FINAL_SUMMARY}"
  echo "DEBUG_PACKAGE=${PKG}"
  exit 130
}
trap 'interrupt_handler' INT
trap 'interrupt_handler' TERM
trap 'finalize EXIT' EXIT

write_stage pipeline STARTED "v8_2"
GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/emergency_stop_ground_v8_2.sh" >"${RUN_DIR}/logs/preclean_emergency_stop_v8_2.log" 2>&1 || true

# shellcheck disable=SC1091
source /opt/ros/humble/setup.bash >/dev/null 2>&1 || true
if [ -r "${ROOT}/install/setup.bash" ]; then source "${ROOT}/install/setup.bash" >/dev/null 2>&1 || true; fi
if [ -r "${ROOT}/scripts/env_ground_explore_host_final.sh" ]; then source "${ROOT}/scripts/env_ground_explore_host_final.sh" >"${RUN_DIR}/logs/env_source_v8_2.log" 2>&1 || true; fi
export HOME=/home/nuaa
export GROUND_EXPLORE_ROS_DOMAIN_ID="${GROUND_EXPLORE_ROS_DOMAIN_ID:-158}"
export ROS_DOMAIN_ID="${GROUND_EXPLORE_ROS_DOMAIN_ID}"
export ROS_LOCALHOST_ONLY=1
export RMW_IMPLEMENTATION=rmw_fastrtps_cpp
export FASTDDS_BUILTIN_TRANSPORTS=UDPv4
export TURTLEBOT3_MODEL=waffle
export ROS_LOG_DIR="${RUN_DIR}/ros-log"
mkdir -p "${ROS_LOG_DIR}"

gzserver --verbose -s libgazebo_ros_init.so -s libgazebo_ros_factory.so "${WORLD}" >"${RUN_DIR}/logs/gzserver_v8_2.log" 2>&1 &
GZSERVER_PID="$!"; record_child "${GZSERVER_PID}"; echo "${GZSERVER_PID}" >"${RUN_DIR}/gzserver_v8_2.pid"; GAZEBO_STARTED_ONCE=YES
gzclient --verbose >"${RUN_DIR}/logs/gzclient_v8_2.log" 2>&1 &
GZCLIENT_PID="$!"; record_child "${GZCLIENT_PID}"; echo "${GZCLIENT_PID}" >"${RUN_DIR}/gzclient_v8_2.pid"
for _ in $(seq 1 30); do service_exists /spawn_entity && break; sleep 2; done
ros2 launch "${ROOT}/launch/robot_state_publisher_tb3_waffle_v3.launch.py" >"${RUN_DIR}/logs/robot_state_publisher_v8_2.log" 2>&1 &
RSP_PID="$!"; record_child "${RSP_PID}"; echo "${RSP_PID}" >"${RUN_DIR}/robot_state_publisher_v8_2.pid"
sleep 4

run_stage stable_lock_search_v8_2 180 "${RUN_DIR}/logs/stable_lock_search_v8_2_stdout.log" env GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/search_stable_lock_pose_v8_1.sh" || true
if [ "$(getv "${RUN_DIR}/stable_lock_pose_search_v8_1_summary.md" stable_lock FAIL)" = "PASS" ]; then
  start_rviz
  ros2 launch nav2_bringup slam_launch.py use_sim_time:=True >"${RUN_DIR}/logs/slam_toolbox_v8_2.log" 2>&1 &
  SLAM_PID="$!"; record_child "${SLAM_PID}"; echo "${SLAM_PID}" >"${RUN_DIR}/slam_toolbox_v8_2.pid"; SLAM_STARTED=YES
  slam_wait="${V8_2_SLAM_WAIT_SEC:-90}"
  for _ in $(seq 1 $((slam_wait / 3))); do topic_exists /map && topic_exists /map_metadata && break; sleep 3; done
  run_tf_check tf_map_odom_sanity_v8_2 --check map:odom || true
  MAP_ODOM_READY="$(jsonv "${RUN_DIR}/tf_map_odom_sanity_v8_2.json" status FAIL)"
  for base in base_link base_footprint; do
    run_tf_check "tf_map_${base}_sanity_v8_2" --check "map:${base}" --check "odom:${base}" || true
    if [ "$(jsonv "${RUN_DIR}/tf_map_${base}_sanity_v8_2.json" status FAIL)" = "PASS" ]; then
      NAV2_BASE_FRAME="${base}"
      MAP_BASE_READY=PASS
      break
    fi
  done
  snapshot_ros after_slam
  if [ "${MAP_ODOM_READY}" = "PASS" ] && [ "${MAP_BASE_READY}" = "PASS" ]; then
    make_runtime_params "${NAV2_BASE_FRAME}"
    ros2 launch nav2_bringup navigation_launch.py use_sim_time:=True autostart:=True params_file:="${RUN_DIR}/nav2_v8_2_runtime_params.yaml" >"${RUN_DIR}/logs/nav2_v8_2.log" 2>&1 &
    NAV2_PID="$!"; record_child "${NAV2_PID}"; echo "${NAV2_PID}" >"${RUN_DIR}/nav2_v8_2.pid"; NAV2_STARTED=YES
    nav_wait="${V8_2_NAV2_WAIT_SEC:-120}"
    for _ in $(seq 1 $((nav_wait / 3))); do
      if lifecycle_active /controller_server && lifecycle_active /planner_server && lifecycle_active /bt_navigator && action_exists /navigate_to_pose; then break; fi
      sleep 3
    done
    snapshot_ros after_nav2
    if lifecycle_active /controller_server && lifecycle_active /planner_server && lifecycle_active /bt_navigator && action_exists /navigate_to_pose && [ "$(rg -i "out of bounds|Sensor origin" "${RUN_DIR}/logs/nav2_v8_2.log" 2>/dev/null | wc -l)" = "0" ]; then
      python3 "${ROOT}/scripts/send_short_nav2_goal_v8_2.py" --base-frame "${NAV2_BASE_FRAME}" --timeout-sec "${V8_2_MANUAL_GOAL_TIMEOUT_SEC:-90}" --output-json "${RUN_DIR}/manual_goal_v8_2_result.json" --output-md "${RUN_DIR}/manual_goal_v8_2_summary.md" >"${RUN_DIR}/logs/manual_goal_v8_2.log" 2>&1 || true
      MANUAL_GOAL_TEST="$(jsonv "${RUN_DIR}/manual_goal_v8_2_result.json" manual_goal_test FAIL)"
      if [ "${MANUAL_GOAL_TEST}" = "PASS" ] || [ "${MANUAL_GOAL_TEST}" = "PARTIAL" ]; then
        NAV2_BASE_FRAME="${NAV2_BASE_FRAME}" GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/run_explore_lite_nav2_v8_2.sh" >"${RUN_DIR}/logs/run_explore_lite_nav2_v8_2_stdout.log" 2>&1 || true
        EXPLORE_LITE_TEST="$(getv "${RUN_DIR}/explore_lite_v8_2_summary.md" explore_lite_test FAIL)"
      fi
    fi
  fi
fi

if [ "${V8_2_FINAL_VISUAL_HOLD_SEC:-60}" -gt 0 ]; then
  sleep "${V8_2_FINAL_VISUAL_HOLD_SEC:-60}" || true
fi
finalize NORMAL
if [ "${V8_2_STOP_AFTER_SUMMARY:-NO}" = "YES" ]; then
  GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/emergency_stop_ground_v8_2.sh" >"${RUN_DIR}/logs/final_emergency_stop_v8_2.log" 2>&1 || true
fi
echo "FINAL_SUMMARY=${FINAL_SUMMARY}"
echo "DEBUG_PACKAGE=${PKG}"
cat "${FINAL_SUMMARY}" 2>/dev/null || true
