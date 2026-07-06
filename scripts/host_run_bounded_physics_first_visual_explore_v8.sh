#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
RUN_DIR="${ROOT}/test-log/$(date +%Y%m%d_%H%M%S)_bounded_physics_first_visual_explore_v8"
LATEST="${ROOT}/test-log/latest"
FINAL_SUMMARY="${RUN_DIR}/BOUNDED_PHYSICS_FIRST_VISUAL_EXPLORE_V8_FINAL_SUMMARY.md"
PKG="${ROOT}/latest_bounded_physics_first_visual_explore_v8_package.tar.gz"
STAGE_STATUS="${RUN_DIR}/summaries/bounded_physics_first_visual_explore_v8_stage_status.md"
WORLD="/opt/ros/humble/share/nav2_bringup/worlds/world_only.model"

FINALIZED=0
INTERRUPTED=0
ABORT_REQUESTED=0
START_EPOCH="$(date +%s)"
START_TIME="$(date -Is)"
GAZEBO_STARTED_ONCE=NO
GAZEBO_RESTART_COUNT=0
STATE_PLUGIN_AVAILABLE=NO
SLAM_STARTED=NO
NAV2_STARTED=NO
MANUAL_GOAL_TEST=SKIP
EXPLORE_LITE_TEST=SKIP
declare -a CHILD_PIDS=()

mkdir -p "${RUN_DIR}/logs" "${RUN_DIR}/summaries" "${RUN_DIR}/snapshots" "${RUN_DIR}/ros-log"
rm -f "${LATEST}"
ln -s "${RUN_DIR}" "${LATEST}"
: >"${STAGE_STATUS}"

write_stage() {
  local stage="$1" status="$2" reason="${3:-}"
  {
    echo "stage=${stage}"
    echo "status=${status}"
    echo "timestamp=$(date -Is)"
    echo "reason=${reason}"
    echo
  } >>"${STAGE_STATUS}"
}
getv() {
  local file="$1" key="$2" default="${3:-UNKNOWN}" got
  got="$(grep -h "^${key}=" "${file}" 2>/dev/null | tail -1 | cut -d= -f2-)"
  [ -n "${got}" ] && echo "${got}" || echo "${default}"
}
jsonv() {
  local file="$1" path="$2" default="${3:-UNKNOWN}"
  python3 - "$file" "$path" "$default" <<'PY'
import json, sys
try:
    with open(sys.argv[1], encoding="utf-8") as f:
        data=json.load(f)
    cur=data
    for p in sys.argv[2].split("."):
        cur=cur[p]
    if isinstance(cur,bool):
        print("YES" if cur else "NO")
    else:
        print(cur)
except Exception:
    print(sys.argv[3])
PY
}
record_child() { local pid="$1"; [ -n "${pid}" ] && CHILD_PIDS+=("${pid}"); }
cleanup_children() {
  local pid
  for pid in "${CHILD_PIDS[@]:-}"; do kill -TERM "${pid}" >/dev/null 2>&1 || true; done
  sleep 2
  for pid in "${CHILD_PIDS[@]:-}"; do kill -0 "${pid}" >/dev/null 2>&1 && kill -KILL "${pid}" >/dev/null 2>&1 || true; done
}
run_stage() {
  local stage="$1" max_seconds="$2" logfile="$3"
  shift 3
  write_stage "${stage}" STARTED "timeout=${max_seconds}s"
  "$@" >"${logfile}" 2>&1 &
  local pid="$!"
  record_child "${pid}"
  echo "${pid}" >"${RUN_DIR}/${stage}.pid"
  local waited=0
  while kill -0 "${pid}" >/dev/null 2>&1; do
    if [ "${ABORT_REQUESTED}" = "1" ]; then kill -TERM "${pid}" >/dev/null 2>&1 || true; return 130; fi
    if [ "${waited}" -ge "${max_seconds}" ]; then
      kill -TERM "${pid}" >/dev/null 2>&1 || true
      sleep 2
      kill -KILL "${pid}" >/dev/null 2>&1 || true
      write_stage "${stage}" FAIL "timeout"
      return 124
    fi
    sleep 2
    waited=$((waited + 2))
  done
  wait "${pid}" >/dev/null 2>&1 || true
  write_stage "${stage}" PASS "completed_or_returned"
}
topic_exists() { timeout 5 ros2 topic list 2>/dev/null | grep -Fxq "$1"; }
service_exists() { timeout 5 ros2 service list 2>/dev/null | grep -Fxq "$1"; }
action_exists() { timeout 5 ros2 action list 2>/dev/null | grep -Fxq "$1"; }
lifecycle_active() { timeout 5 ros2 lifecycle get "$1" 2>/dev/null | grep -qi "active"; }
tf_echo_log() {
  local parent="$1" child="$2" out="$3"
  timeout 8 ros2 run tf2_ros tf2_echo "${parent}" "${child}" >"${out}" 2>&1 && grep -q "Translation:" "${out}"
}
parse_tf_metric() {
  local file="$1" metric="$2"
  awk -v metric="${metric}" '
    /Translation:/ {
      line=$0; gsub(/.*\\[/,"",line); gsub(/\\].*/,"",line); split(line,a,",");
      tx=a[1]+0; ty=a[2]+0; tz=a[3]+0;
    }
    /RPY \\(radian\\)/ {
      line=$0; gsub(/.*\\[/,"",line); gsub(/\\].*/,"",line); split(line,a,",");
      rr=a[1]*57.2957795; pp=a[2]*57.2957795; yy=a[3]*57.2957795;
    }
    END {
      if (metric=="x") print tx;
      else if (metric=="y") print ty;
      else if (metric=="z") print tz;
      else if (metric=="roll") print rr;
      else if (metric=="pitch") print pp;
      else if (metric=="yaw") print yy;
      else print "UNKNOWN";
    }' "${file}" 2>/dev/null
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
  } >"${RUN_DIR}/logs/v8_env.log"
}
snapshot_ros() {
  local tag="$1"
  {
    echo "# ROS Snapshot ${tag}"
    echo "generated_at=$(date -Is)"
    echo "nodes:"
    timeout 8 ros2 node list || true
    echo "topics:"
    timeout 8 ros2 topic list || true
    echo "services:"
    timeout 8 ros2 service list || true
    echo "actions:"
    timeout 8 ros2 action list || true
  } >"${RUN_DIR}/snapshots/ros_snapshot_${tag}.txt"
}

selected_json_path() {
  if [ -r "${RUN_DIR}/selected_safe_pose_v8.env" ]; then
    # shellcheck disable=SC1090
    source "${RUN_DIR}/selected_safe_pose_v8.env"
    echo "${V8_SELECTED_JSON:-}"
  fi
}

map_odom_ready_value=FAIL
map_odom_z=UNKNOWN
map_odom_roll=UNKNOWN
map_odom_pitch=UNKNOWN
check_map_odom_sanity() {
  local log="${RUN_DIR}/logs/tf_map_odom_v8.log"
  map_odom_ready_value=FAIL
  if tf_echo_log map odom "${log}"; then
    map_odom_z="$(parse_tf_metric "${log}" z)"
    map_odom_roll="$(parse_tf_metric "${log}" roll)"
    map_odom_pitch="$(parse_tf_metric "${log}" pitch)"
    if awk -v z="${map_odom_z}" -v r="${map_odom_roll}" -v p="${map_odom_pitch}" 'BEGIN {az=(z<0?-z:z); ar=(r<0?-r:r); ap=(p<0?-p:p); exit !((az<=0.25)&&(ar<=5)&&(ap<=5))}'; then
      map_odom_ready_value=PASS
    fi
  fi
}

write_final_summary() {
  local reason="${1:-UNKNOWN}" end_epoch duration clean_file cand_file selected_json entity_state entity_roll entity_pitch odom_x odom_y odom_close scan_count tf_odom tf_static selected_pose candidate_count candidate_pass_count clean_status remaining_count manual_dist explore_dist frontier_count path_count cmd_count costmap_count robot_flip final_status failure_class next_action
  end_epoch="$(date +%s)"
  duration=$((end_epoch - START_EPOCH))
  clean_file="${RUN_DIR}/clean_stale_ground_explore_v8_summary.md"
  cand_file="${RUN_DIR}/candidate_search_v8_summary.md"
  selected_json="$(selected_json_path)"
  [ -n "${selected_json}" ] || selected_json="${RUN_DIR}/candidates/no_selected.json"
  selected_pose="$(getv "${cand_file}" selected_pose NONE)"
  candidate_count="$(getv "${cand_file}" candidate_count 0)"
  candidate_pass_count="$(getv "${cand_file}" candidate_pass_count 0)"
  clean_status="$(getv "${clean_file}" clean_stale_processes_v8 UNKNOWN)"
  remaining_count="$(getv "${clean_file}" remaining_suspicious_pid_count UNKNOWN)"
  entity_state="$(jsonv "${selected_json}" entity_state.available FAIL)"
  entity_roll="$(jsonv "${selected_json}" entity_state.roll_deg UNKNOWN)"
  entity_pitch="$(jsonv "${selected_json}" entity_state.pitch_deg UNKNOWN)"
  odom_x="$(jsonv "${selected_json}" odom.x UNKNOWN)"
  odom_y="$(jsonv "${selected_json}" odom.y UNKNOWN)"
  odom_close="$(jsonv "${selected_json}" odom.close_to_spawn FAIL)"
  scan_count="$(jsonv "${selected_json}" scan.valid_count 0)"
  tf_odom="$(jsonv "${selected_json}" tf.tf_odom_base_ready FAIL)"
  tf_static="$(jsonv "${selected_json}" tf.tf_base_static_ready FAIL)"
  manual_dist="$(getv "${RUN_DIR}/manual_goal_v4_summary.md" odom_moved_distance_m 0)"
  explore_dist="$(getv "${RUN_DIR}/explore_lite_v4_summary.md" odom_moved_distance_m 0)"
  frontier_count="$(getv "${RUN_DIR}/explore_lite_v4_summary.md" frontier_count_observed 0)"
  path_count="$(ls "${RUN_DIR}"/logs/*plan* 2>/dev/null | wc -l | tr -d ' ')"
  cmd_count="$(grep -R "cmd_vel_nonzero_seen=PASS" "${RUN_DIR}" 2>/dev/null | wc -l | tr -d ' ')"
  costmap_count="$(rg -i "Robot is out of bounds of the costmap|Sensor origin .*out of map bounds" "${RUN_DIR}/logs" "${RUN_DIR}/ros-log" 2>/dev/null | wc -l | tr -d ' ')"
  robot_flip=NO
  awk -v r="${entity_roll}" -v p="${entity_pitch}" 'BEGIN {ar=(r<0?-r:r); ap=(p<0?-p:p); exit !((ar>5)||(ap>5))}' && robot_flip=YES || true
  final_status=PASS
  failure_class=NONE
  next_action=RUN_LONG_VALIDATION
  if [ "${ABORT_REQUESTED}" = "1" ]; then final_status=FAIL; failure_class=INTERRUPTED; next_action=RERUN_AFTER_EMERGENCY_STOP;
  elif [ "${clean_status}" = "FAIL" ]; then final_status=FAIL; failure_class=STALE_GRAPH_NOT_CLEAN; next_action=RUN_EMERGENCY_STOP;
  elif [ "${candidate_pass_count}" = "0" ]; then final_status=FAIL; failure_class="$(getv "${cand_file}" failure_class NO_BOUNDED_PHYSICS_STABLE_POSE)"; next_action=FIX_ROBOT_PHYSICS;
  elif [ "${map_odom_ready_value}" != "PASS" ]; then final_status=FAIL; failure_class=SLAM_MAP_ODOM_UNSTABLE; next_action=FIX_SLAM_MAP_ODOM;
  elif [ "${NAV2_STARTED}" != "YES" ]; then final_status=PARTIAL; failure_class=NAV2_NOT_STARTED; next_action=FIX_NAV2;
  elif [ "${MANUAL_GOAL_TEST}" != "PASS" ]; then final_status=FAIL; failure_class=MANUAL_GOAL_FAILED; next_action=FIX_MANUAL_GOAL;
  elif [ "${EXPLORE_LITE_TEST}" != "PASS" ]; then final_status=PARTIAL; failure_class=EXPLORE_NOT_CONFIRMED; next_action=FIX_EXPLORE;
  fi
  cat >"${FINAL_SUMMARY}" <<EOF
# Bounded Physics First Visual Explore V8 Final Summary

project_root=${ROOT}
run_dir=${RUN_DIR}
start_time=${START_TIME}
end_time=$(date -Is)
duration_sec=${duration}
interrupted=$([ "${INTERRUPTED}" = "1" ] && echo YES || echo NO)
ros_domain_id=${ROS_DOMAIN_ID:-UNKNOWN}
ros_localhost_only=${ROS_LOCALHOST_ONLY:-UNKNOWN}
fastdds_builtin_transports=${FASTDDS_BUILTIN_TRANSPORTS:-UNKNOWN}
clean_stale_processes=${clean_status}
remaining_suspicious_pids=$(getv "${clean_file}" remaining_suspicious_pids NONE)
gazebo_started_once=${GAZEBO_STARTED_ONCE}
gazebo_restart_count=${GAZEBO_RESTART_COUNT}
state_plugin_available=${STATE_PLUGIN_AVAILABLE}
spawn_service_available=$(getv "${cand_file}" spawn_service_available UNKNOWN)
delete_service_available=$(getv "${cand_file}" delete_service_available UNKNOWN)
bounds=${V8_BOUNDS_X_MIN:-0.0},${V8_BOUNDS_X_MAX:-4.98},${V8_BOUNDS_Y_MIN:-0.0},${V8_BOUNDS_Y_MAX:-4.98}
candidate_count=${candidate_count}
candidate_pass_count=${candidate_pass_count}
selected_pose=${selected_pose}
selected_pose_inside_bounds=$(jsonv "${selected_json}" inside_bounds FAIL)
entity_state_available=${entity_state}
entity_pose=$(jsonv "${selected_json}" entity_state.x UNKNOWN),$(jsonv "${selected_json}" entity_state.y UNKNOWN),$(jsonv "${selected_json}" entity_state.z UNKNOWN)
entity_roll_deg=${entity_roll}
entity_pitch_deg=${entity_pitch}
odom_pose=${odom_x},${odom_y},$(jsonv "${selected_json}" odom.z UNKNOWN)
odom_close_to_spawn=${odom_close}
scan_valid_count=${scan_count}
tf_odom_base_ready=${tf_odom}
tf_base_static_ready=${tf_static}
slam_started=${SLAM_STARTED}
map_topic=$(topic_exists /map && echo PASS || echo FAIL)
map_odom_ready=${map_odom_ready_value}
map_odom_translation=UNKNOWN,UNKNOWN,${map_odom_z}
map_odom_roll_deg=${map_odom_roll}
map_odom_pitch_deg=${map_odom_pitch}
nav2_started=${NAV2_STARTED}
nav2_lifecycle_active=$(if lifecycle_active /controller_server && lifecycle_active /planner_server && lifecycle_active /bt_navigator; then echo PASS; else echo FAIL; fi)
manual_goal_test=${MANUAL_GOAL_TEST}
manual_odom_distance_m=${manual_dist}
explore_lite_test=${EXPLORE_LITE_TEST}
explore_odom_distance_m=${explore_dist}
frontier_or_goal_count=${frontier_count}
path_count=${path_count}
cmd_vel_nonzero_count=${cmd_count}
costmap_out_of_bounds_count=${costmap_count}
robot_flip_detected=${robot_flip}
final_status=${final_status}
failure_class=${failure_class}
next_recommended_action=${next_action}

GROUND_EXPLORE_V4_V8_BOUNDED_PHYSICS_FIRST_SUMMARY
root=${ROOT}
log_dir=${RUN_DIR}
debug_package=${PKG}
ros_domain_id=${ROS_DOMAIN_ID:-UNKNOWN}
clean_stale_processes=${clean_status}
remaining_suspicious_pid_count=${remaining_count}
gazebo_started_once=${GAZEBO_STARTED_ONCE}
gazebo_restart_count=${GAZEBO_RESTART_COUNT}
inplace_respawn=YES
bounds=${V8_BOUNDS_X_MIN:-0.0},${V8_BOUNDS_X_MAX:-4.98},${V8_BOUNDS_Y_MIN:-0.0},${V8_BOUNDS_Y_MAX:-4.98}
candidate_count=${candidate_count}
candidate_pass_count=${candidate_pass_count}
selected_pose=${selected_pose}
selected_pose_inside_bounds=$(jsonv "${selected_json}" inside_bounds FAIL)
entity_state_available=${entity_state}
entity_roll_deg=${entity_roll}
entity_pitch_deg=${entity_pitch}
odom_x=${odom_x}
odom_y=${odom_y}
odom_close_to_spawn=${odom_close}
scan_valid_count=${scan_count}
tf_odom_base_ready=${tf_odom}
tf_base_static_ready=${tf_static}
slam_map_odom_ready=${map_odom_ready_value}
map_odom_z=${map_odom_z}
map_odom_roll_deg=${map_odom_roll}
map_odom_pitch_deg=${map_odom_pitch}
nav2_lifecycle_active=$(if lifecycle_active /controller_server && lifecycle_active /planner_server && lifecycle_active /bt_navigator; then echo PASS; else echo FAIL; fi)
manual_goal_test=${MANUAL_GOAL_TEST}
manual_odom_distance_m=${manual_dist}
explore_lite_test=${EXPLORE_LITE_TEST}
explore_odom_distance_m=${explore_dist}
frontier_or_goal_count=${frontier_count}
path_count=${path_count}
cmd_vel_nonzero_count=${cmd_count}
costmap_out_of_bounds_count=${costmap_count}
robot_flip_detected=${robot_flip}
interrupted=$([ "${INTERRUPTED}" = "1" ] && echo YES || echo NO)
final_status=${final_status}
failure_class=${failure_class}
user_next_file=${FINAL_SUMMARY}
fallback_upload=${PKG}
EOF
}

finalize() {
  local reason="${1:-UNKNOWN}"
  if [ "${FINALIZED}" = "1" ]; then return 0; fi
  FINALIZED=1
  write_final_summary "${reason}"
  GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/export_bounded_physics_first_visual_explore_v8_package.sh" "${RUN_DIR}" >"${RUN_DIR}/logs/export_v8_package.log" 2>&1 || true
}

interrupt_handler() {
  ABORT_REQUESTED=1
  INTERRUPTED=1
  cleanup_children
  GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/emergency_stop_ground_v8.sh" >"${RUN_DIR}/logs/interrupt_emergency_stop_v8.log" 2>&1 || true
  finalize INTERRUPTED
  echo "summary=${FINAL_SUMMARY}"
  echo "package=${PKG}"
  exit 130
}
trap 'interrupt_handler' INT
trap 'interrupt_handler' TERM
trap 'finalize EXIT' EXIT

write_stage pipeline STARTED "physics_first_v8"
GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/clean_stale_ground_explore_v8.sh" >"${RUN_DIR}/logs/clean_stale_ground_explore_v8.log" 2>&1 || true

# shellcheck disable=SC1091
source "${ROOT}/scripts/env_ground_explore_host_final.sh" >"${RUN_DIR}/logs/env_ground_explore_host_final_v8_source.log" 2>&1 || true
export HOME="/home/nuaa"
export GROUND_EXPLORE_ROS_DOMAIN_ID="${GROUND_EXPLORE_ROS_DOMAIN_ID:-158}"
export ROS_DOMAIN_ID="${GROUND_EXPLORE_ROS_DOMAIN_ID}"
export ROS_LOCALHOST_ONLY=1
export RMW_IMPLEMENTATION=rmw_fastrtps_cpp
export FASTDDS_BUILTIN_TRANSPORTS=UDPv4
export TURTLEBOT3_MODEL=waffle
export ROS_LOG_DIR="${RUN_DIR}/ros-log"
write_env_log

GAZEBO_ARGS=(--verbose -s libgazebo_ros_init.so -s libgazebo_ros_factory.so)
if [ -r /opt/ros/humble/lib/libgazebo_ros_state.so ]; then
  GAZEBO_ARGS+=(-s libgazebo_ros_state.so)
  STATE_PLUGIN_AVAILABLE=YES
else
  echo "STATE_PLUGIN_UNAVAILABLE" >"${RUN_DIR}/logs/gazebo_state_plugin_status.log"
fi
GAZEBO_ARGS+=("${WORLD}")

gzserver "${GAZEBO_ARGS[@]}" >"${RUN_DIR}/logs/gzserver_v8.log" 2>&1 &
GZSERVER_PID="$!"
record_child "${GZSERVER_PID}"
echo "${GZSERVER_PID}" >"${RUN_DIR}/gzserver_v8.pid"
GAZEBO_STARTED_ONCE=YES
gzclient --verbose >"${RUN_DIR}/logs/gzclient_v8.log" 2>&1 &
GZCLIENT_PID="$!"
record_child "${GZCLIENT_PID}"
echo "${GZCLIENT_PID}" >"${RUN_DIR}/gzclient_v8.pid"
write_stage gazebo STARTED "gzserver_pid=${GZSERVER_PID}"

for _ in $(seq 1 30); do
  service_exists /spawn_entity && break
  sleep 2
done
snapshot_ros "after_gazebo"

ros2 launch "${ROOT}/launch/robot_state_publisher_tb3_waffle_v3.launch.py" >"${RUN_DIR}/logs/robot_state_publisher_v8.log" 2>&1 &
RSP_PID="$!"
record_child "${RSP_PID}"
echo "${RSP_PID}" >"${RUN_DIR}/robot_state_publisher_v8.pid"
sleep 4

run_stage bounded_inplace_respawn_search_v8 900 "${RUN_DIR}/logs/search_bounded_inplace_respawn_pose_v8_stdout.log" env GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/search_bounded_inplace_respawn_pose_v8.sh" || true

if [ -r "${RUN_DIR}/selected_safe_pose_v8.env" ]; then
  # shellcheck disable=SC1090
  source "${RUN_DIR}/selected_safe_pose_v8.env"
  ros2 launch nav2_bringup slam_launch.py use_sim_time:=True >"${RUN_DIR}/logs/slam_toolbox_v8.log" 2>&1 &
  SLAM_PID="$!"
  record_child "${SLAM_PID}"
  echo "${SLAM_PID}" >"${RUN_DIR}/slam_toolbox_v8.pid"
  SLAM_STARTED=YES
  for _ in $(seq 1 30); do
    topic_exists /map && break
    sleep 2
  done
  check_map_odom_sanity
  snapshot_ros "after_slam"
  if [ "${map_odom_ready_value}" = "PASS" ]; then
    ros2 launch nav2_bringup navigation_launch.py use_sim_time:=True autostart:=True >"${RUN_DIR}/logs/nav2_v8.log" 2>&1 &
    NAV2_PID="$!"
    record_child "${NAV2_PID}"
    echo "${NAV2_PID}" >"${RUN_DIR}/nav2_v8.pid"
    NAV2_STARTED=YES
    for _ in $(seq 1 45); do
      if lifecycle_active /controller_server && lifecycle_active /planner_server && lifecycle_active /bt_navigator && action_exists /navigate_to_pose; then
        break
      fi
      sleep 2
    done
    snapshot_ros "after_nav2"
    if lifecycle_active /controller_server && lifecycle_active /planner_server && lifecycle_active /bt_navigator && action_exists /navigate_to_pose; then
      run_stage manual_goal_v8 120 "${RUN_DIR}/logs/manual_goal_v8_stdout.log" env GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/host_run_manual_goal_v4.sh" || true
      MANUAL_GOAL_TEST="$(getv "${RUN_DIR}/manual_goal_v4_summary.md" manual_goal_v4 FAIL)"
      if [ "${MANUAL_GOAL_TEST}" = "PASS" ]; then
        run_stage explore_lite_v8 180 "${RUN_DIR}/logs/explore_lite_v8_stdout.log" env GROUND_EXPLORE_RUN_DIR="${RUN_DIR}" bash "${ROOT}/scripts/host_run_explore_lite_v4.sh" || true
        EXPLORE_LITE_TEST="$(getv "${RUN_DIR}/explore_lite_v4_summary.md" explore_lite_v4 FAIL)"
      else
        cat >"${RUN_DIR}/explore_lite_v4_summary.md" <<EOF
explore_lite_v4=SKIP
root_cause=Manual goal did not pass; explore_lite is gated by manual movement evidence.
odom_moved_distance_m=0
frontier_count_observed=0
EOF
      fi
    fi
  fi
else
  cat >"${RUN_DIR}/manual_goal_v4_summary.md" <<EOF
manual_goal_v4=SKIP
root_cause=No bounded physics stable safe pose selected.
odom_moved_distance_m=0
EOF
  cat >"${RUN_DIR}/explore_lite_v4_summary.md" <<EOF
explore_lite_v4=SKIP
root_cause=No bounded physics stable safe pose selected.
odom_moved_distance_m=0
frontier_count_observed=0
EOF
fi

write_stage pipeline FINISHED "normal_tail_reached"
finalize NORMAL
echo "summary=${FINAL_SUMMARY}"
echo "package=${PKG}"
cat "${FINAL_SUMMARY}" 2>/dev/null || true
