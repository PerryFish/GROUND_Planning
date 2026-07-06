#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
RUN_DIR="${ROOT}/test-log/$(date +%Y%m%d_%H%M%S)_stable_lock_rviz_nav2_explore_v8_1"
LATEST="${ROOT}/test-log/latest"
FINAL_SUMMARY="${RUN_DIR}/STABLE_LOCK_RVIZ_NAV2_EXPLORE_V8_1_FINAL_SUMMARY.md"
PKG="${ROOT}/latest_stable_lock_rviz_nav2_explore_v8_1_package.tar.gz"
WORLD="/opt/ros/humble/share/nav2_bringup/worlds/world_only.model"
STAGE_STATUS="${RUN_DIR}/summaries/stable_lock_rviz_nav2_explore_v8_1_stage_status.md"

FINALIZED=0
INTERRUPTED=0
ABORT_REQUESTED=0
START_TIME="$(date -Is)"
START_EPOCH="$(date +%s)"
GAZEBO_STARTED_ONCE=NO
GAZEBO_RESTART_COUNT=0
STATE_PLUGIN_LOADED_BY_SERVER_ARG=NO
STATE_PLUGIN_ERROR_SEEN=NO
RVIZ_STARTED=NO
RVIZ_PID=NONE
SLAM_STARTED=NO
NAV2_STARTED=NO
MANUAL_GOAL_TEST=SKIP
EXPLORE_LITE_TEST=SKIP
MAP_ODOM_READY=FAIL
MAP_ODOM_Z=UNKNOWN
MAP_ODOM_ROLL=UNKNOWN
MAP_ODOM_PITCH=UNKNOWN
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
candidate_count_recovered() {
  local n
  n="$(awk 'END{print (NR>0?NR-1:0)}' "${RUN_DIR}/candidate_results_v8_1.csv" 2>/dev/null || echo 0)"
  [ "${n}" = "0" ] && n="$(wc -l <"${RUN_DIR}/candidate_results_v8_1.jsonl" 2>/dev/null || echo 0)"
  echo "${n}"
}
candidate_pass_count_recovered() {
  python3 - "${RUN_DIR}/candidate_results_v8_1.jsonl" <<'PY'
import json, sys
c=0
try:
    for line in open(sys.argv[1], encoding="utf-8"):
        if line.strip() and json.loads(line).get("status") == "PASS":
            c += 1
except Exception:
    pass
print(c)
PY
}
selected_json() {
  [ -r "${RUN_DIR}/selected_stable_pose_v8_1.json" ] && echo "${RUN_DIR}/selected_stable_pose_v8_1.json" || echo "${RUN_DIR}/none_selected_v8_1.json"
}
topic_exists() { timeout 5 ros2 topic list 2>/dev/null | grep -Fxq "$1"; }
action_exists() { timeout 5 ros2 action list 2>/dev/null | grep -Fxq "$1"; }
service_exists() { timeout 5 ros2 service list 2>/dev/null | grep -Fxq "$1"; }
lifecycle_active() { timeout 5 ros2 lifecycle get "$1" 2>/dev/null | grep -qi "active"; }
tf_echo_log() {
  local parent="$1" child="$2" out="$3"
  timeout 8 ros2 run tf2_ros tf2_echo "${parent}" "${child}" >"${out}" 2>&1 && grep -q "Translation:" "${out}"
}
parse_tf_metric() {
  awk -v metric="$2" '
    /Translation:/ {line=$0; gsub(/.*\[/,"",line); gsub(/\].*/,"",line); split(line,a,","); tx=a[1]+0; ty=a[2]+0; tz=a[3]+0}
    /RPY \(radian\)/ {line=$0; gsub(/.*\[/,"",line); gsub(/\].*/,"",line); split(line,a,","); rr=a[1]*57.2957795; pp=a[2]*57.2957795}
    END {if(metric=="z") print tz; else if(metric=="roll") print rr; else if(metric=="pitch") print pp; else print "UNKNOWN"}' "$1" 2>/dev/null
}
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
write_env_log() {
  {
    echo "HOME=${HOME:-}"
    echo "DISPLAY=${DISPLAY:-}"
    echo "XAUTHORITY=${XAUTHORITY:-}"
    echo "XDG_RUNTIME_DIR=${XDG_RUNTIME_DIR:-}"
    echo "ROS_DISTRO=${ROS_DISTRO:-}"
    echo "ROS_DOMAIN_ID=${ROS_DOMAIN_ID:-}"
    echo "ROS_LOCALHOST_ONLY=${ROS_LOCALHOST_ONLY:-}"
    echo "RMW_IMPLEMENTATION=${RMW_IMPLEMENTATION:-}"
    echo "FASTDDS_BUILTIN_TRANSPORTS=${FASTDDS_BUILTIN_TRANSPORTS:-}"
    echo "TURTLEBOT3_MODEL=${TURTLEBOT3_MODEL:-}"
    echo "GAZEBO_MODEL_PATH=${GAZEBO_MODEL_PATH:-}"
    echo "GAZEBO_PLUGIN_PATH=${GAZEBO_PLUGIN_PATH:-}"
    echo "LD_LIBRARY_PATH=${LD_LIBRARY_PATH:-}"
    echo "AMENT_PREFIX_PATH=${AMENT_PREFIX_PATH:-}"
  } >"${RUN_DIR}/logs/v8_1_env.log"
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
    sleep 2; waited=$((waited+2))
  done
  wait "${pid}" >/dev/null 2>&1 || true
  write_stage "${stage}" PASS completed
}
check_map_odom() {
  local log="${RUN_DIR}/logs/tf_map_odom_v8_1.log"
  MAP_ODOM_READY=FAIL
  if tf_echo_log map odom "${log}"; then
    MAP_ODOM_Z="$(parse_tf_metric "${log}" z)"
    MAP_ODOM_ROLL="$(parse_tf_metric "${log}" roll)"
    MAP_ODOM_PITCH="$(parse_tf_metric "${log}" pitch)"
    if awk -v z="${MAP_ODOM_Z}" -v r="${MAP_ODOM_ROLL}" -v p="${MAP_ODOM_PITCH}" 'BEGIN{az=(z<0?-z:z); ar=(r<0?-r:r); ap=(p<0?-p:p); exit !((az<=0.25)&&(ar<=5)&&(ap<=5))}'; then
      MAP_ODOM_READY=PASS
    fi
  fi
}
start_rviz_observe() {
  local cfg="${ROOT}/rviz/ground_explore_v4_visual.rviz"
  [ -r "${cfg}" ] || cfg="/opt/ros/humble/share/nav2_bringup/rviz/nav2_default_view.rviz"
  rviz2 -d "${cfg}" >"${RUN_DIR}/logs/rviz_observe_v8_1.log" 2>&1 &
  RVIZ_PID="$!"; RVIZ_STARTED=YES; record_child "${RVIZ_PID}"
  echo "${RVIZ_PID}" >"${RUN_DIR}/rviz_observe_v8_1.pid"
  cat >"${RUN_DIR}/rviz_observe_v8_1_summary.md" <<EOF
rviz_started=YES
rviz_pid=${RVIZ_PID}
rviz_config=${cfg}
rviz_started_after_stable_lock=YES
EOF
}
write_final_summary() {
  local reason="${1:-UNKNOWN}" end_epoch duration clean_status remaining selected candidate_count candidate_pass selected_idx selected_pose mode entity entity_req odom_close drift scan_count imu_recv imu_roll imu_pitch tf_odom tf_static stable_lock manual_dist explore_dist frontier path_count cmd_count costmap_count flip final_status failure_class
  end_epoch="$(date +%s)"; duration=$((end_epoch-START_EPOCH))
  selected="$(selected_json)"
  candidate_count="$(candidate_count_recovered)"
  candidate_pass="$(candidate_pass_count_recovered)"
  selected_idx="$(getv "${RUN_DIR}/stable_lock_pose_search_v8_1_summary.md" selected_candidate_index NONE)"
  selected_pose="$(getv "${RUN_DIR}/stable_lock_pose_search_v8_1_summary.md" selected_pose NONE)"
  mode="$(jsonv "${selected}" physics_pass_mode FAIL)"
  entity="$(jsonv "${selected}" entity_state.available FAIL)"
  entity_req="$(jsonv "${selected}" entity_state_required NO)"
  odom_close="$(jsonv "${selected}" odom.close_to_spawn FAIL)"
  drift="$(jsonv "${RUN_DIR}/stable_lock_hold_v8_1.json" odom.drift_m "$(jsonv "${selected}" odom.drift_m UNKNOWN)")"
  scan_count="$(jsonv "${selected}" scan.valid_count 0)"
  imu_recv="$(jsonv "${selected}" imu.received FAIL)"
  imu_roll="$(jsonv "${selected}" imu.roll_deg UNKNOWN)"
  imu_pitch="$(jsonv "${selected}" imu.pitch_deg UNKNOWN)"
  tf_odom="$(jsonv "${selected}" tf.tf_odom_base_ready FAIL)"
  tf_static="$(jsonv "${selected}" tf.tf_base_static_ready FAIL)"
  stable_lock="$(getv "${RUN_DIR}/stable_lock_pose_search_v8_1_summary.md" stable_lock FAIL)"
  clean_status="$(getv "${RUN_DIR}/emergency_stop_ground_v8_1_summary.md" clean_stale_processes_v8_1 UNKNOWN)"
  remaining="$(getv "${RUN_DIR}/emergency_stop_ground_v8_1_summary.md" remaining_suspicious_pid_count UNKNOWN)"
  manual_dist="$(getv "${RUN_DIR}/manual_goal_v4_summary.md" odom_moved_distance_m 0)"
  explore_dist="$(getv "${RUN_DIR}/explore_lite_v4_summary.md" odom_moved_distance_m 0)"
  frontier="$(getv "${RUN_DIR}/explore_lite_v4_summary.md" frontier_count_observed 0)"
  path_count="$(ls "${RUN_DIR}"/logs/*plan* 2>/dev/null | wc -l | tr -d ' ')"
  cmd_count="$(grep -R "cmd_vel_nonzero_seen=PASS" "${RUN_DIR}" 2>/dev/null | wc -l | tr -d ' ')"
  costmap_count="$(rg -i "Robot is out of bounds of the costmap|Sensor origin .*out of map bounds" "${RUN_DIR}/logs" "${RUN_DIR}/ros-log" 2>/dev/null | wc -l | tr -d ' ')"
  flip=NO
  awk -v r="${imu_roll}" -v p="${imu_pitch}" 'BEGIN{ar=(r<0?-r:r); ap=(p<0?-p:p); exit !((ar>8)||(ap>8))}' && flip=YES || true
  final_status=PASS; failure_class=NONE
  if [ "${ABORT_REQUESTED}" = "1" ]; then final_status=FAIL; failure_class=INTERRUPTED
  elif [ "${stable_lock}" != "PASS" ]; then final_status=FAIL; failure_class=STABLE_LOCK_FAILED
  elif [ "${MAP_ODOM_READY}" != "PASS" ]; then final_status=FAIL; failure_class=SLAM_MAP_ODOM_UNSTABLE
  elif [ "${NAV2_STARTED}" != "YES" ]; then final_status=PARTIAL; failure_class=NAV2_NOT_STARTED
  elif [ "${MANUAL_GOAL_TEST}" != "PASS" ]; then final_status=FAIL; failure_class=MANUAL_GOAL_FAILED
  elif [ "${EXPLORE_LITE_TEST}" != "PASS" ]; then final_status=PARTIAL; failure_class=EXPLORE_NOT_CONFIRMED
  fi
  cat >"${FINAL_SUMMARY}" <<EOF
# Stable Lock RViz Nav2 Explore V8.1 Final Summary

generated_at=$(date -Is)
run_dir=${RUN_DIR}
finalizer_reason=${reason}
duration_sec=${duration}
interrupted=$([ "${INTERRUPTED}" = "1" ] && echo YES || echo NO)

GROUND_EXPLORE_V4_V8_1_STABLE_LOCK_RVIZ_NAV2_EXPLORE_SUMMARY
root=${ROOT}
log_dir=${RUN_DIR}
debug_package=${PKG}
ros_domain_id=${ROS_DOMAIN_ID:-UNKNOWN}
clean_stale_processes=${clean_status}
gazebo_started_once=${GAZEBO_STARTED_ONCE}
gazebo_restart_count=${GAZEBO_RESTART_COUNT}
state_plugin_loaded_by_server_arg=${STATE_PLUGIN_LOADED_BY_SERVER_ARG}
state_plugin_error_seen=${STATE_PLUGIN_ERROR_SEEN}
inplace_respawn=YES
candidate_count=${candidate_count}
candidate_pass_count=${candidate_pass}
selected_candidate_index=${selected_idx}
selected_pose=${selected_pose}
physics_pass_mode=${mode}
entity_state_available=${entity}
entity_state_required=${entity_req}
odom_close_to_spawn=${odom_close}
odom_drift_m=${drift}
scan_valid_count=${scan_count}
imu_received=${imu_recv}
imu_roll_deg=${imu_roll}
imu_pitch_deg=${imu_pitch}
tf_odom_base_ready=${tf_odom}
tf_base_static_ready=${tf_static}
stable_lock=${stable_lock}
rviz_started=${RVIZ_STARTED}
rviz_started_after_stable_lock=$([ "${RVIZ_STARTED}" = "YES" ] && echo YES || echo NO)
slam_started=${SLAM_STARTED}
slam_map_odom_ready=${MAP_ODOM_READY}
map_odom_z=${MAP_ODOM_Z}
map_odom_roll_deg=${MAP_ODOM_ROLL}
map_odom_pitch_deg=${MAP_ODOM_PITCH}
nav2_started=${NAV2_STARTED}
nav2_lifecycle_active=$(if lifecycle_active /controller_server && lifecycle_active /planner_server && lifecycle_active /bt_navigator; then echo PASS; else echo FAIL; fi)
manual_goal_test=${MANUAL_GOAL_TEST}
manual_odom_distance_m=${manual_dist}
explore_lite_test=${EXPLORE_LITE_TEST}
explore_odom_distance_m=${explore_dist}
frontier_or_goal_count=${frontier}
path_count=${path_count}
cmd_vel_nonzero_count=${cmd_count}
costmap_out_of_bounds_count=${costmap_count}
robot_flip_detected=${flip}
interrupted=$([ "${INTERRUPTED}" = "1" ] && echo YES || echo NO)
final_status=${final_status}
failure_class=${failure_class}
user_next_file=${FINAL_SUMMARY}
fallback_upload=${PKG}
remaining_suspicious_pid_count=${remaining}
EOF
}
finalize() {
  local reason="${1:-UNKNOWN}"
  [ "${FINALIZED}" = "1" ] && return 0
  FINALIZED=1
  write_final_summary "${reason}"
  GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/export_stable_lock_rviz_nav2_explore_v8_1_package.sh" "${RUN_DIR}" >"${RUN_DIR}/logs/export_v8_1_package.log" 2>&1 || true
}
interrupt_handler() {
  ABORT_REQUESTED=1; INTERRUPTED=1
  cleanup_children
  GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/emergency_stop_ground_v8_1.sh" >"${RUN_DIR}/logs/interrupt_emergency_stop_v8_1.log" 2>&1 || true
  finalize INTERRUPTED
  echo "FINAL_SUMMARY=${FINAL_SUMMARY}"
  echo "DEBUG_PACKAGE=${PKG}"
  exit 130
}
trap 'interrupt_handler' INT
trap 'interrupt_handler' TERM
trap 'finalize EXIT' EXIT

write_stage pipeline STARTED "v8_1_stable_lock"
GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/emergency_stop_ground_v8_1.sh" >"${RUN_DIR}/logs/preclean_emergency_stop_v8_1.log" 2>&1 || true

# shellcheck disable=SC1091
source "${ROOT}/scripts/env_ground_explore_host_final.sh" >"${RUN_DIR}/logs/env_source_v8_1.log" 2>&1 || true
export HOME="/home/nuaa"
export GROUND_EXPLORE_ROS_DOMAIN_ID="${GROUND_EXPLORE_ROS_DOMAIN_ID:-158}"
export ROS_DOMAIN_ID="${GROUND_EXPLORE_ROS_DOMAIN_ID}"
export ROS_LOCALHOST_ONLY=1
export RMW_IMPLEMENTATION=rmw_fastrtps_cpp
export FASTDDS_BUILTIN_TRANSPORTS=UDPv4
export TURTLEBOT3_MODEL=waffle
export ROS_LOG_DIR="${RUN_DIR}/ros-log"
mkdir -p "${ROS_LOG_DIR}"
{
  echo "HOME=${HOME:-}"; echo "DISPLAY=${DISPLAY:-}"; echo "XAUTHORITY=${XAUTHORITY:-}"; echo "XDG_RUNTIME_DIR=${XDG_RUNTIME_DIR:-}"
  echo "ROS_DISTRO=${ROS_DISTRO:-}"; echo "ROS_DOMAIN_ID=${ROS_DOMAIN_ID:-}"; echo "ROS_LOCALHOST_ONLY=${ROS_LOCALHOST_ONLY:-}"
  echo "RMW_IMPLEMENTATION=${RMW_IMPLEMENTATION:-}"; echo "FASTDDS_BUILTIN_TRANSPORTS=${FASTDDS_BUILTIN_TRANSPORTS:-}"
  echo "TURTLEBOT3_MODEL=${TURTLEBOT3_MODEL:-}"
} >"${RUN_DIR}/logs/v8_1_env.log"

gzserver --verbose -s libgazebo_ros_init.so -s libgazebo_ros_factory.so "${WORLD}" >"${RUN_DIR}/logs/gzserver_v8_1.log" 2>&1 &
GZSERVER_PID="$!"; record_child "${GZSERVER_PID}"; echo "${GZSERVER_PID}" >"${RUN_DIR}/gzserver_v8_1.pid"; GAZEBO_STARTED_ONCE=YES
gzclient --verbose >"${RUN_DIR}/logs/gzclient_v8_1.log" 2>&1 &
GZCLIENT_PID="$!"; record_child "${GZCLIENT_PID}"; echo "${GZCLIENT_PID}" >"${RUN_DIR}/gzclient_v8_1.pid"
for _ in $(seq 1 30); do service_exists /spawn_entity && break; sleep 2; done
service_exists /spawn_entity || write_stage gazebo FAIL "spawn_entity_missing"
service_exists /delete_entity || write_stage gazebo PARTIAL "delete_entity_missing"

ros2 launch "${ROOT}/launch/robot_state_publisher_tb3_waffle_v3.launch.py" >"${RUN_DIR}/logs/robot_state_publisher_v8_1.log" 2>&1 &
RSP_PID="$!"; record_child "${RSP_PID}"; echo "${RSP_PID}" >"${RUN_DIR}/robot_state_publisher_v8_1.pid"
sleep 4

run_stage stable_lock_pose_search_v8_1 360 "${RUN_DIR}/logs/search_stable_lock_pose_v8_1_stdout.log" env GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/search_stable_lock_pose_v8_1.sh" || true

if [ -r "${RUN_DIR}/selected_stable_pose_v8_1.env" ] && [ "$(getv "${RUN_DIR}/stable_lock_pose_search_v8_1_summary.md" stable_lock FAIL)" = "PASS" ]; then
  start_rviz_observe
  sleep 5
  ros2 launch nav2_bringup slam_launch.py use_sim_time:=True >"${RUN_DIR}/logs/slam_toolbox_v8_1.log" 2>&1 &
  SLAM_PID="$!"; record_child "${SLAM_PID}"; echo "${SLAM_PID}" >"${RUN_DIR}/slam_toolbox_v8_1.pid"; SLAM_STARTED=YES
  for _ in $(seq 1 30); do topic_exists /map && break; sleep 2; done
  check_map_odom
  snapshot_ros "after_slam"
  if [ "${MAP_ODOM_READY}" = "PASS" ]; then
    ros2 launch nav2_bringup navigation_launch.py use_sim_time:=True autostart:=True >"${RUN_DIR}/logs/nav2_v8_1.log" 2>&1 &
    NAV2_PID="$!"; record_child "${NAV2_PID}"; echo "${NAV2_PID}" >"${RUN_DIR}/nav2_v8_1.pid"; NAV2_STARTED=YES
    for _ in $(seq 1 45); do
      if lifecycle_active /controller_server && lifecycle_active /planner_server && lifecycle_active /bt_navigator && action_exists /navigate_to_pose; then break; fi
      sleep 2
    done
    snapshot_ros "after_nav2"
    if lifecycle_active /controller_server && lifecycle_active /planner_server && lifecycle_active /bt_navigator && action_exists /navigate_to_pose; then
      run_stage manual_goal_v8_1 120 "${RUN_DIR}/logs/manual_goal_v8_1_stdout.log" env GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/host_run_manual_goal_v4.sh" || true
      MANUAL_GOAL_TEST="$(getv "${RUN_DIR}/manual_goal_v4_summary.md" manual_goal_v4 FAIL)"
      if [ "${MANUAL_GOAL_TEST}" = "PASS" ]; then
        run_stage explore_lite_v8_1 180 "${RUN_DIR}/logs/explore_lite_v8_1_stdout.log" env GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/host_run_explore_lite_v4.sh" || true
        EXPLORE_LITE_TEST="$(getv "${RUN_DIR}/explore_lite_v4_summary.md" explore_lite_v4 FAIL)"
      else
        cat >"${RUN_DIR}/explore_lite_v4_summary.md" <<EOF
explore_lite_v4=SKIP
root_cause=Manual goal did not pass; explore_lite is gated.
odom_moved_distance_m=0
frontier_count_observed=0
EOF
      fi
    fi
  fi
else
  cat >"${RUN_DIR}/rviz_observe_v8_1_summary.md" <<EOF
rviz_started=NO
rviz_started_after_stable_lock=NO
rviz_failure_reason=stable_lock_not_pass
EOF
fi

write_stage pipeline FINISHED normal_tail
finalize NORMAL
echo "FINAL_SUMMARY=${FINAL_SUMMARY}"
echo "DEBUG_PACKAGE=${PKG}"
cat "${FINAL_SUMMARY}" 2>/dev/null || true
