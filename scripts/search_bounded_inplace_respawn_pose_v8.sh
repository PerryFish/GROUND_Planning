#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LATEST="${ROOT}/test-log/latest"
RUN_DIR="${GROUND_EXPLORE_RUN_DIR:-${LATEST}}"
if [ -L "${RUN_DIR}" ]; then RUN_DIR="$(readlink -f "${RUN_DIR}")"; fi
mkdir -p "${RUN_DIR}/logs" "${RUN_DIR}/summaries" "${RUN_DIR}/candidates"
rm -f "${LATEST}"
ln -s "${RUN_DIR}" "${LATEST}"

SUMMARY="${RUN_DIR}/candidate_search_v8_summary.md"
CSV="${RUN_DIR}/candidate_results_v8.csv"
JSONL="${RUN_DIR}/candidate_results_v8.jsonl"
SELECTED_ENV="${RUN_DIR}/selected_safe_pose_v8.env"
ROBOT_NAME="${V8_ROBOT_NAME:-turtlebot3_waffle}"
MODEL_FILE="${V8_TB3_MODEL_FILE:-/opt/ros/humble/share/nav2_bringup/worlds/waffle.model}"

# shellcheck disable=SC1091
source "${ROOT}/scripts/env_ground_explore_host_final.sh" >"${RUN_DIR}/logs/search_bounded_v8_env_source.log" 2>&1 || true
export HOME="/home/nuaa"
export ROS_DOMAIN_ID="${GROUND_EXPLORE_ROS_DOMAIN_ID:-${ROS_DOMAIN_ID:-158}}"
export ROS_LOCALHOST_ONLY="${ROS_LOCALHOST_ONLY:-1}"
export RMW_IMPLEMENTATION="${RMW_IMPLEMENTATION:-rmw_fastrtps_cpp}"
export FASTDDS_BUILTIN_TRANSPORTS="${FASTDDS_BUILTIN_TRANSPORTS:-UDPv4}"

X_MIN="${V8_BOUNDS_X_MIN:-0.0}"
X_MAX="${V8_BOUNDS_X_MAX:-4.98}"
Y_MIN="${V8_BOUNDS_Y_MIN:-0.0}"
Y_MAX="${V8_BOUNDS_Y_MAX:-4.98}"
Z_LIST="${V8_CANDIDATE_Z_LIST:-0.08,0.12,0.05}"
XY_LIST="${V8_CANDIDATE_XY_LIST:-0.6,0.6 1.0,1.0 1.5,1.5 2.0,2.0 2.5,2.5 3.0,3.0 3.5,3.5 4.0,4.0 1.0,2.0 2.0,1.0 2.0,3.0 3.0,2.0}"
MAX_CANDIDATES="${V8_MAX_CANDIDATES:-36}"

service_exists() { timeout 5 ros2 service list 2>/dev/null | grep -Fxq "$1"; }
json_field() {
  local file="$1" path="$2" default="${3:-UNKNOWN}"
  python3 - "$file" "$path" "$default" <<'PY'
import json, sys
file, path, default = sys.argv[1:4]
try:
    with open(file, encoding="utf-8") as f:
        data = json.load(f)
    cur = data
    for part in path.split("."):
        cur = cur[part]
    if isinstance(cur, bool):
        print("YES" if cur else "NO")
    else:
        print(cur)
except Exception:
    print(default)
PY
}
inside_bounds() {
  awk -v x="$1" -v y="$2" -v xmin="${X_MIN}" -v xmax="${X_MAX}" -v ymin="${Y_MIN}" -v ymax="${Y_MAX}" 'BEGIN {exit !((x>=xmin)&&(x<=xmax)&&(y>=ymin)&&(y<=ymax))}'
}

spawn_service_available=FAIL
delete_service_available=FAIL
delete_entity_unavailable=NO
if service_exists /spawn_entity; then spawn_service_available=PASS; fi
if service_exists /delete_entity; then delete_service_available=PASS; fi
if [ "${delete_service_available}" != "PASS" ]; then delete_entity_unavailable=YES; fi

cat >"${CSV}" <<'EOF'
candidate_index,x,y,z,yaw,inside_bounds,delete_status,spawn_status,entity_state_available,entity_pose_x,entity_pose_y,entity_pose_z,entity_roll_deg,entity_pitch_deg,odom_received,odom_x,odom_y,odom_z,odom_roll_deg,odom_pitch_deg,odom_close_to_spawn,scan_received,scan_valid_count,scan_min,scan_mean,scan_max,tf_odom_base_ready,tf_base_static_ready,map_odom_present_before_slam,costmap_out_of_bounds_count,physics_stable,candidate_status,failure_reasons
EOF
: >"${JSONL}"
rm -f "${SELECTED_ENV}"

candidate_count=0
candidate_pass_count=0
failure_class=NONE
selected_pose=NONE

if [ "${spawn_service_available}" != "PASS" ]; then
  failure_class=SPAWN_ENTITY_SERVICE_UNAVAILABLE
fi

IFS=',' read -r -a z_values <<<"${Z_LIST}"
for xy in ${XY_LIST}; do
  IFS=',' read -r x y <<<"${xy}"
  for z in "${z_values[@]}"; do
    [ "${candidate_count}" -ge "${MAX_CANDIDATES}" ] && break 2
    yaw="0.0"
    candidate_count=$((candidate_count + 1))
    idx="${candidate_count}"
    cand_json="${RUN_DIR}/candidates/candidate_${idx}.json"
    cand_spawn_log="${RUN_DIR}/logs/candidate_${idx}_spawn.log"
    cand_delete_log="${RUN_DIR}/logs/candidate_${idx}_delete.log"
    inside=FAIL
    inside_bounds "${x}" "${y}" && inside=PASS
    delete_status=SKIP
    spawn_status=FAIL

    if [ "${inside}" != "PASS" ]; then
      cat >"${cand_json}" <<EOF
{"candidate_index": ${idx}, "requested_pose": {"x": ${x}, "y": ${y}, "z": ${z}, "yaw": ${yaw}}, "bounds": {"x_min": ${X_MIN}, "x_max": ${X_MAX}, "y_min": ${Y_MIN}, "y_max": ${Y_MAX}}, "inside_bounds": "FAIL", "status": "FAIL", "failure_reasons": ["REQUESTED_POSE_OUTSIDE_BOUNDS"], "entity_state": {"available": "FAIL"}, "odom": {"received": "FAIL"}, "scan": {"received": "FAIL", "valid_count": 0}, "tf": {"tf_odom_base_ready": "FAIL", "tf_base_static_ready": "FAIL"}, "physics_stable": "FAIL", "selected_robot_base_frame": "NONE", "safe_pose": false}
EOF
    elif [ "${spawn_service_available}" != "PASS" ]; then
      cat >"${cand_json}" <<EOF
{"candidate_index": ${idx}, "requested_pose": {"x": ${x}, "y": ${y}, "z": ${z}, "yaw": ${yaw}}, "bounds": {"x_min": ${X_MIN}, "x_max": ${X_MAX}, "y_min": ${Y_MIN}, "y_max": ${Y_MAX}}, "inside_bounds": "PASS", "status": "FAIL", "failure_reasons": ["SPAWN_ENTITY_SERVICE_UNAVAILABLE"], "entity_state": {"available": "FAIL"}, "odom": {"received": "FAIL"}, "scan": {"received": "FAIL", "valid_count": 0}, "tf": {"tf_odom_base_ready": "FAIL", "tf_base_static_ready": "FAIL"}, "physics_stable": "FAIL", "selected_robot_base_frame": "NONE", "safe_pose": false}
EOF
    else
      if [ "${delete_service_available}" = "PASS" ]; then
        timeout 10 ros2 service call /delete_entity gazebo_msgs/srv/DeleteEntity "{name: '${ROBOT_NAME}'}" >"${cand_delete_log}" 2>&1 || true
        delete_status=RUN
        sleep 2
      elif [ "${candidate_count}" -gt 1 ]; then
        failure_class=DELETE_ENTITY_UNAVAILABLE_SINGLE_ROBOT_NOT_GUARANTEED
        cat >"${cand_json}" <<EOF
{"candidate_index": ${idx}, "requested_pose": {"x": ${x}, "y": ${y}, "z": ${z}, "yaw": ${yaw}}, "bounds": {"x_min": ${X_MIN}, "x_max": ${X_MAX}, "y_min": ${Y_MIN}, "y_max": ${Y_MAX}}, "inside_bounds": "PASS", "status": "FAIL", "failure_reasons": ["DELETE_ENTITY_UNAVAILABLE_SINGLE_ROBOT_NOT_GUARANTEED"], "entity_state": {"available": "FAIL"}, "odom": {"received": "FAIL"}, "scan": {"received": "FAIL", "valid_count": 0}, "tf": {"tf_odom_base_ready": "FAIL", "tf_base_static_ready": "FAIL"}, "physics_stable": "FAIL", "selected_robot_base_frame": "NONE", "safe_pose": false}
EOF
        break 2
      fi

      timeout 25 ros2 run gazebo_ros spawn_entity.py -entity "${ROBOT_NAME}" -file "${MODEL_FILE}" -x "${x}" -y "${y}" -z "${z}" -Y "${yaw}" >"${cand_spawn_log}" 2>&1 && spawn_status=PASS || spawn_status=FAIL
      sleep "${V8_POST_SPAWN_SETTLE_SEC:-8}"
      python3 "${ROOT}/scripts/evaluate_tb3_bounded_physics_pose_v8.py" \
        --candidate-index "${idx}" \
        --x "${x}" --y "${y}" --z "${z}" --yaw "${yaw}" \
        --x-min "${X_MIN}" --x-max "${X_MAX}" --y-min "${Y_MIN}" --y-max "${Y_MAX}" \
        --robot-name "${ROBOT_NAME}" --timeout-sec "${V8_EVAL_TIMEOUT_SEC:-14}" --output "${cand_json}" \
        >"${RUN_DIR}/logs/candidate_${idx}_eval.log" 2>&1 || true
      if [ ! -s "${cand_json}" ]; then
        cat >"${cand_json}" <<EOF
{"candidate_index": ${idx}, "requested_pose": {"x": ${x}, "y": ${y}, "z": ${z}, "yaw": ${yaw}}, "bounds": {"x_min": ${X_MIN}, "x_max": ${X_MAX}, "y_min": ${Y_MIN}, "y_max": ${Y_MAX}}, "inside_bounds": "${inside}", "status": "FAIL", "failure_reasons": ["EVALUATOR_DID_NOT_WRITE_JSON"], "entity_state": {"available": "FAIL"}, "odom": {"received": "FAIL"}, "scan": {"received": "FAIL", "valid_count": 0}, "tf": {"tf_odom_base_ready": "FAIL", "tf_base_static_ready": "FAIL"}, "physics_stable": "FAIL", "selected_robot_base_frame": "NONE", "safe_pose": false}
EOF
      fi
    fi

    cat "${cand_json}" >>"${JSONL}"
    status="$(json_field "${cand_json}" status FAIL)"
    safe="$(json_field "${cand_json}" safe_pose NO)"
    reasons="$(json_field "${cand_json}" failure_reasons NONE | tr ',' ';')"
    entity_available="$(json_field "${cand_json}" entity_state.available FAIL)"
    entity_x="$(json_field "${cand_json}" entity_state.x UNKNOWN)"
    entity_y="$(json_field "${cand_json}" entity_state.y UNKNOWN)"
    entity_z="$(json_field "${cand_json}" entity_state.z UNKNOWN)"
    entity_roll="$(json_field "${cand_json}" entity_state.roll_deg UNKNOWN)"
    entity_pitch="$(json_field "${cand_json}" entity_state.pitch_deg UNKNOWN)"
    odom_received="$(json_field "${cand_json}" odom.received FAIL)"
    odom_x="$(json_field "${cand_json}" odom.x UNKNOWN)"
    odom_y="$(json_field "${cand_json}" odom.y UNKNOWN)"
    odom_z="$(json_field "${cand_json}" odom.z UNKNOWN)"
    odom_roll="$(json_field "${cand_json}" odom.roll_deg UNKNOWN)"
    odom_pitch="$(json_field "${cand_json}" odom.pitch_deg UNKNOWN)"
    odom_close="$(json_field "${cand_json}" odom.close_to_spawn FAIL)"
    scan_received="$(json_field "${cand_json}" scan.received FAIL)"
    scan_count="$(json_field "${cand_json}" scan.valid_count 0)"
    scan_min="$(json_field "${cand_json}" scan.min UNKNOWN)"
    scan_mean="$(json_field "${cand_json}" scan.mean UNKNOWN)"
    scan_max="$(json_field "${cand_json}" scan.max UNKNOWN)"
    tf_odom="$(json_field "${cand_json}" tf.tf_odom_base_ready FAIL)"
    tf_static="$(json_field "${cand_json}" tf.tf_base_static_ready FAIL)"
    map_odom_before="$(json_field "${cand_json}" tf.map_odom_present_before_slam NO)"
    physics="$(json_field "${cand_json}" physics_stable FAIL)"
    printf '%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,"%s"\n' \
      "${idx}" "${x}" "${y}" "${z}" "${yaw}" "${inside}" "${delete_status}" "${spawn_status}" "${entity_available}" "${entity_x}" "${entity_y}" "${entity_z}" "${entity_roll}" "${entity_pitch}" "${odom_received}" "${odom_x}" "${odom_y}" "${odom_z}" "${odom_roll}" "${odom_pitch}" "${odom_close}" "${scan_received}" "${scan_count}" "${scan_min}" "${scan_mean}" "${scan_max}" "${tf_odom}" "${tf_static}" "${map_odom_before}" "0" "${physics}" "${status}" "${reasons}" >>"${CSV}"

    if [ "${status}" = "PASS" ] && [ "${safe}" = "YES" ]; then
      candidate_pass_count=$((candidate_pass_count + 1))
      selected_pose="${x},${y},${z},${yaw}"
      frame="$(json_field "${cand_json}" selected_robot_base_frame NONE)"
      cat >"${SELECTED_ENV}" <<EOF
V8_SELECTED_X=${x}
V8_SELECTED_Y=${y}
V8_SELECTED_Z=${z}
V8_SELECTED_YAW=${yaw}
V8_SELECTED_ROBOT_BASE_FRAME=${frame}
V8_SELECTED_CANDIDATE_INDEX=${idx}
V8_SELECTED_JSON=${cand_json}
EOF
      break 2
    fi
  done
done

result=FAIL
[ "${candidate_pass_count}" -gt 0 ] && result=PASS
[ "${failure_class}" = "NONE" ] || true
if [ "${result}" = "FAIL" ] && [ "${failure_class}" = "NONE" ]; then
  failure_class=NO_BOUNDED_PHYSICS_STABLE_POSE
fi

cat >"${SUMMARY}" <<EOF
# Candidate Search V8 Summary

generated_at=$(date -Is)
spawn_service_available=${spawn_service_available}
delete_service_available=${delete_service_available}
delete_entity_unavailable=${delete_entity_unavailable}
bounds=${X_MIN},${X_MAX},${Y_MIN},${Y_MAX}
candidate_count=${candidate_count}
candidate_pass_count=${candidate_pass_count}
selected_pose=${selected_pose}
selected_safe_pose_env=${SELECTED_ENV}
candidate_search_v8=${result}
failure_class=${failure_class}
csv=${CSV}
jsonl=${JSONL}
EOF
cat "${SUMMARY}"
[ "${result}" = "PASS" ] && exit 0 || exit 10
