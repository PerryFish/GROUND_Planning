#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LATEST="${ROOT}/test-log/latest"
RUN_DIR="${GROUND_EXPLORE_RUN_DIR:-${LATEST}}"
if [ -L "${RUN_DIR}" ]; then RUN_DIR="$(readlink -f "${RUN_DIR}")"; fi
mkdir -p "${RUN_DIR}/logs" "${RUN_DIR}/candidates" "${RUN_DIR}/summaries"
rm -f "${LATEST}"
ln -s "${RUN_DIR}" "${LATEST}"

SUMMARY="${RUN_DIR}/stable_lock_pose_search_v8_1_summary.md"
CSV="${RUN_DIR}/candidate_results_v8_1.csv"
JSONL="${RUN_DIR}/candidate_results_v8_1.jsonl"
SELECTED_ENV="${RUN_DIR}/selected_stable_pose_v8_1.env"
SELECTED_JSON="${RUN_DIR}/selected_stable_pose_v8_1.json"
HOLD_JSON="${RUN_DIR}/stable_lock_hold_v8_1.json"
ROBOT_NAME="${V8_1_ROBOT_NAME:-turtlebot3_waffle}"
MODEL_FILE="${V8_1_TB3_MODEL_FILE:-/opt/ros/humble/share/nav2_bringup/worlds/waffle.model}"

# shellcheck disable=SC1091
source "${ROOT}/scripts/env_ground_explore_host_final.sh" >"${RUN_DIR}/logs/search_v8_1_env_source.log" 2>&1 || true
export HOME="/home/nuaa"
export ROS_DOMAIN_ID="${GROUND_EXPLORE_ROS_DOMAIN_ID:-${ROS_DOMAIN_ID:-158}}"
export ROS_LOCALHOST_ONLY="${ROS_LOCALHOST_ONLY:-1}"
export RMW_IMPLEMENTATION="${RMW_IMPLEMENTATION:-rmw_fastrtps_cpp}"
export FASTDDS_BUILTIN_TRANSPORTS="${FASTDDS_BUILTIN_TRANSPORTS:-UDPv4}"

X_MIN="${V8_1_BOUNDS_X_MIN:-0.0}"
X_MAX="${V8_1_BOUNDS_X_MAX:-4.98}"
Y_MIN="${V8_1_BOUNDS_Y_MIN:-0.0}"
Y_MAX="${V8_1_BOUNDS_Y_MAX:-4.98}"
XY_LIST="${V8_1_CANDIDATE_XY_LIST:-0.6,0.6 1.0,1.0 1.5,1.5 2.0,2.0 2.5,2.5}"
Z_LIST="${V8_1_CANDIDATE_Z_LIST:-0.08,0.12,0.05}"
MAX_CANDIDATES="${V8_1_MAX_CANDIDATES:-12}"

service_exists() { timeout 5 ros2 service list 2>/dev/null | grep -Fxq "$1"; }
json_field() {
  python3 - "$1" "$2" "${3:-UNKNOWN}" <<'PY'
import json, sys
try:
    with open(sys.argv[1], encoding="utf-8") as f: data=json.load(f)
    cur=data
    for p in sys.argv[2].split("."): cur=cur[p]
    if isinstance(cur, bool): print("YES" if cur else "NO")
    else: print(cur)
except Exception:
    print(sys.argv[3])
PY
}
inside_bounds() {
  awk -v x="$1" -v y="$2" -v xmin="${X_MIN}" -v xmax="${X_MAX}" -v ymin="${Y_MIN}" -v ymax="${Y_MAX}" 'BEGIN {exit !((x>=xmin)&&(x<=xmax)&&(y>=ymin)&&(y<=ymax))}'
}

spawn_service_available=FAIL
delete_service_available=FAIL
service_exists /spawn_entity && spawn_service_available=PASS
service_exists /delete_entity && delete_service_available=PASS

cat >"${CSV}" <<'EOF'
candidate_index,x,y,z,yaw,inside_bounds,delete_status,spawn_status,status,physics_pass_mode,entity_state_available,entity_state_required,odom_close_to_spawn,odom_drift_m,scan_valid_count,imu_received,imu_roll_deg,imu_pitch_deg,tf_odom_base_ready,tf_base_static_ready,selected_robot_base_frame,failure_reasons
EOF
: >"${JSONL}"
rm -f "${SELECTED_ENV}" "${SELECTED_JSON}" "${HOLD_JSON}"

candidate_count=0
candidate_pass_count=0
selected_candidate_index=NONE
selected_pose=NONE
failure_class=NONE

for xy in ${XY_LIST}; do
  IFS=',' read -r x y <<<"${xy}"
  IFS=',' read -r -a z_values <<<"${Z_LIST}"
  for z in "${z_values[@]}"; do
    [ "${candidate_count}" -ge "${MAX_CANDIDATES}" ] && break 2
    yaw=0.0
    candidate_count=$((candidate_count + 1))
    idx="${candidate_count}"
    cand_json="${RUN_DIR}/candidates/candidate_${idx}_v8_1.json"
    inside=FAIL
    inside_bounds "${x}" "${y}" && inside=PASS
    delete_status=SKIP
    spawn_status=FAIL
    if [ "${inside}" != "PASS" ]; then
      cat >"${cand_json}" <<EOF
{"candidate_index": ${idx}, "requested_pose": {"x": ${x}, "y": ${y}, "z": ${z}, "yaw": ${yaw}}, "status": "FAIL", "physics_pass_mode": "FAIL", "failure_reasons": ["REQUESTED_POSE_OUTSIDE_BOUNDS"], "safe_pose": false}
EOF
    elif [ "${spawn_service_available}" != "PASS" ]; then
      cat >"${cand_json}" <<EOF
{"candidate_index": ${idx}, "requested_pose": {"x": ${x}, "y": ${y}, "z": ${z}, "yaw": ${yaw}}, "status": "FAIL", "physics_pass_mode": "FAIL", "failure_reasons": ["SPAWN_ENTITY_SERVICE_UNAVAILABLE"], "safe_pose": false}
EOF
      failure_class=SPAWN_ENTITY_SERVICE_UNAVAILABLE
    else
      if [ "${delete_service_available}" = "PASS" ]; then
        timeout 10 ros2 service call /delete_entity gazebo_msgs/srv/DeleteEntity "{name: '${ROBOT_NAME}'}" >"${RUN_DIR}/logs/candidate_${idx}_delete_v8_1.log" 2>&1 || true
        delete_status=RUN
        sleep 2
      elif [ "${idx}" -gt 1 ]; then
        failure_class=DELETE_ENTITY_UNAVAILABLE_SINGLE_ROBOT_NOT_GUARANTEED
        break 2
      fi
      timeout 25 ros2 run gazebo_ros spawn_entity.py -entity "${ROBOT_NAME}" -file "${MODEL_FILE}" -x "${x}" -y "${y}" -z "${z}" -Y "${yaw}" >"${RUN_DIR}/logs/candidate_${idx}_spawn_v8_1.log" 2>&1 && spawn_status=PASS || spawn_status=FAIL
      sleep "${V8_1_POST_SPAWN_SETTLE_SEC:-7}"
      python3 "${ROOT}/scripts/evaluate_tb3_stable_lock_pose_v8_1.py" \
        --candidate-index "${idx}" --x "${x}" --y "${y}" --z "${z}" --yaw "${yaw}" \
        --x-min "${X_MIN}" --x-max "${X_MAX}" --y-min "${Y_MIN}" --y-max "${Y_MAX}" \
        --robot-name "${ROBOT_NAME}" --spawn-status "${spawn_status}" --timeout-sec "${V8_1_EVAL_TIMEOUT_SEC:-12}" --output "${cand_json}" \
        >"${RUN_DIR}/logs/candidate_${idx}_eval_v8_1.log" 2>&1 || true
    fi
    [ -s "${cand_json}" ] || echo '{"status":"FAIL","physics_pass_mode":"FAIL","failure_reasons":["EVALUATOR_DID_NOT_WRITE_JSON"],"safe_pose":false}' >"${cand_json}"
    cat "${cand_json}" >>"${JSONL}"
    status="$(json_field "${cand_json}" status FAIL)"
    mode="$(json_field "${cand_json}" physics_pass_mode FAIL)"
    entity="$(json_field "${cand_json}" entity_state.available FAIL)"
    entity_req="$(json_field "${cand_json}" entity_state_required NO)"
    odom_close="$(json_field "${cand_json}" odom.close_to_spawn FAIL)"
    drift="$(json_field "${cand_json}" odom.drift_m UNKNOWN)"
    scan_count="$(json_field "${cand_json}" scan.valid_count 0)"
    imu_recv="$(json_field "${cand_json}" imu.received FAIL)"
    imu_roll="$(json_field "${cand_json}" imu.roll_deg UNKNOWN)"
    imu_pitch="$(json_field "${cand_json}" imu.pitch_deg UNKNOWN)"
    tf_odom="$(json_field "${cand_json}" tf.tf_odom_base_ready FAIL)"
    tf_static="$(json_field "${cand_json}" tf.tf_base_static_ready FAIL)"
    frame="$(json_field "${cand_json}" selected_robot_base_frame NONE)"
    reasons="$(json_field "${cand_json}" failure_reasons NONE | tr ',' ';')"
    printf '%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,"%s"\n' \
      "${idx}" "${x}" "${y}" "${z}" "${yaw}" "${inside}" "${delete_status}" "${spawn_status}" "${status}" "${mode}" "${entity}" "${entity_req}" "${odom_close}" "${drift}" "${scan_count}" "${imu_recv}" "${imu_roll}" "${imu_pitch}" "${tf_odom}" "${tf_static}" "${frame}" "${reasons}" >>"${CSV}"
    if [ "${status}" = "PASS" ]; then
      candidate_pass_count=$((candidate_pass_count + 1))
      selected_candidate_index="${idx}"
      selected_pose="${x},${y},${z},${yaw}"
      cp "${cand_json}" "${SELECTED_JSON}"
      cat >"${SELECTED_ENV}" <<EOF
V8_1_SELECTED_X=${x}
V8_1_SELECTED_Y=${y}
V8_1_SELECTED_Z=${z}
V8_1_SELECTED_YAW=${yaw}
V8_1_SELECTED_CANDIDATE_INDEX=${idx}
V8_1_SELECTED_ROBOT_BASE_FRAME=${frame}
V8_1_SELECTED_JSON=${SELECTED_JSON}
V8_1_PHYSICS_PASS_MODE=${mode}
EOF
      python3 "${ROOT}/scripts/evaluate_tb3_stable_lock_pose_v8_1.py" \
        --candidate-index "${idx}" --x "${x}" --y "${y}" --z "${z}" --yaw "${yaw}" \
        --x-min "${X_MIN}" --x-max "${X_MAX}" --y-min "${Y_MIN}" --y-max "${Y_MAX}" \
        --robot-name "${ROBOT_NAME}" --spawn-status PASS --timeout-sec "${V8_1_STABLE_LOCK_HOLD_SEC:-14}" --output "${HOLD_JSON}" \
        >"${RUN_DIR}/logs/stable_lock_hold_v8_1.log" 2>&1 || true
      hold_status="$(json_field "${HOLD_JSON}" status FAIL)"
      if [ "${hold_status}" = "PASS" ]; then
        stable_lock=PASS
      else
        stable_lock=FAIL
        failure_class=STABLE_LOCK_LOST_AFTER_SELECTION
      fi
      break 2
    fi
  done
done

[ "${candidate_pass_count}" -gt 0 ] || stable_lock=FAIL
if [ "${failure_class}" = "NONE" ] && [ "${candidate_pass_count}" -eq 0 ]; then failure_class=NO_STABLE_LOCK_POSE; fi
result=FAIL
[ "${candidate_pass_count}" -gt 0 ] && [ "${stable_lock:-FAIL}" = "PASS" ] && result=PASS
cat >"${SUMMARY}" <<EOF
# Stable Lock Pose Search V8.1 Summary

generated_at=$(date -Is)
spawn_service_available=${spawn_service_available}
delete_service_available=${delete_service_available}
candidate_count=${candidate_count}
candidate_pass_count=${candidate_pass_count}
selected_candidate_index=${selected_candidate_index}
selected_pose=${selected_pose}
stable_lock=${stable_lock:-FAIL}
stable_lock_pose_search_v8_1=${result}
failure_class=${failure_class}
csv=${CSV}
jsonl=${JSONL}
selected_env=${SELECTED_ENV}
selected_json=${SELECTED_JSON}
stable_lock_hold_json=${HOLD_JSON}
EOF
cat "${SUMMARY}"
[ "${result}" = "PASS" ] && exit 0 || exit 10
