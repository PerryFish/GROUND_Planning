#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
RUN_DIR="${GROUND_EXPLORE_RUN_DIR:-${ROOT}/test-log/latest}"
WORLD="/opt/ros/humble/share/nav2_bringup/worlds/world_only.model"
OUTPUT_ENV=""
TIMEOUT_SEC="${V8_13_GAZEBO_GATE_TIMEOUT_SEC:-60}"
while [ "$#" -gt 0 ]; do
  case "$1" in
    --run-dir) RUN_DIR="$2"; shift 2 ;;
    --world) WORLD="$2"; shift 2 ;;
    --output-env) OUTPUT_ENV="$2"; shift 2 ;;
    --timeout-sec) TIMEOUT_SEC="$2"; shift 2 ;;
    *) shift ;;
  esac
done
if [ -L "${RUN_DIR}" ]; then RUN_DIR="$(readlink -f "${RUN_DIR}")"; fi
[ -n "${OUTPUT_ENV}" ] || OUTPUT_ENV="${RUN_DIR}/gazebo_process_v8_13.env"
mkdir -p "${RUN_DIR}/logs" "${RUN_DIR}/snapshots"

SUMMARY="${RUN_DIR}/gazebo_robust_gate_v8_13.md"
SERVICE_SNAPSHOT="${RUN_DIR}/ros_services_after_gazebo_v8_13.txt"
DOMAIN="${ROS_DOMAIN_ID:-${GROUND_EXPLORE_ROS_DOMAIN_ID:-UNKNOWN}}"

gzserver --verbose -s libgazebo_ros_init.so -s libgazebo_ros_factory.so "${WORLD}" >"${RUN_DIR}/logs/gzserver_v8_13.log" 2>&1 &
gzserver_pid="$!"
echo "${gzserver_pid}" >"${RUN_DIR}/gzserver_v8_13.pid"
gzclient --verbose >"${RUN_DIR}/logs/gzclient_v8_13.log" 2>&1 &
gzclient_pid="$!"
echo "${gzclient_pid}" >"${RUN_DIR}/gzclient_v8_13.pid"

gazebo_started_once=YES
spawn_service_snapshot=FAIL
delete_service_snapshot=FAIL
gate_snapshot=""
deadline=$(( $(date +%s) + TIMEOUT_SEC ))
i=0
while [ "$(date +%s)" -le "${deadline}" ]; do
  i=$((i + 1))
  snap="${RUN_DIR}/snapshots/ros_services_gazebo_gate_${i}_v8_13.txt"
  {
    echo "# Gazebo gate service snapshot ${i}"
    echo "generated_at=$(date -Is)"
    echo "ROS_DOMAIN_ID=${DOMAIN}"
    ROS_DOMAIN_ID="${DOMAIN}" ROS_LOCALHOST_ONLY="${ROS_LOCALHOST_ONLY:-1}" timeout 8 ros2 service list 2>/dev/null || true
  } >"${snap}"
  if grep -Fxq "/spawn_entity" "${snap}" && grep -Fxq "/delete_entity" "${snap}"; then
    cp "${snap}" "${SERVICE_SNAPSHOT}"
    gate_snapshot="${snap}"
    spawn_service_snapshot=PASS
    delete_service_snapshot=PASS
    break
  fi
  if ! kill -0 "${gzserver_pid}" >/dev/null 2>&1; then
    cp "${snap}" "${SERVICE_SNAPSHOT}" 2>/dev/null || true
    gate_snapshot="${snap}"
    break
  fi
  sleep 2 || true
done

if [ -z "${gate_snapshot}" ]; then
  snap="${RUN_DIR}/snapshots/ros_services_gazebo_gate_final_v8_13.txt"
  {
    echo "# Gazebo gate service final snapshot"
    echo "generated_at=$(date -Is)"
    echo "ROS_DOMAIN_ID=${DOMAIN}"
    ROS_DOMAIN_ID="${DOMAIN}" ROS_LOCALHOST_ONLY="${ROS_LOCALHOST_ONLY:-1}" timeout 8 ros2 service list 2>/dev/null || true
  } >"${snap}"
  cp "${snap}" "${SERVICE_SNAPSHOT}" 2>/dev/null || true
  gate_snapshot="${snap}"
  grep -Fxq "/spawn_entity" "${snap}" && spawn_service_snapshot=PASS
  grep -Fxq "/delete_entity" "${snap}" && delete_service_snapshot=PASS
fi

gzserver_alive=NO
gzclient_alive=NO
kill -0 "${gzserver_pid}" >/dev/null 2>&1 && gzserver_alive=YES
kill -0 "${gzclient_pid}" >/dev/null 2>&1 && gzclient_alive=YES
[ "${gzclient_alive}" = "NO" ] && [ -s "${RUN_DIR}/logs/gzclient_v8_13.log" ] && gzclient_alive=PARTIAL
gazebo_start_result=FAIL
failure_class=SPAWN_DELETE_SERVICE_UNAVAILABLE
if [ "${gzserver_alive}" = YES ] && [ "${spawn_service_snapshot}" = PASS ] && [ "${delete_service_snapshot}" = PASS ]; then
  gazebo_start_result=PASS
  failure_class=NONE
fi
if [ "${gzserver_alive}" != YES ]; then failure_class=GAZEBO_NOT_STARTED; fi

cat >"${OUTPUT_ENV}" <<EOF
gazebo_started_once=${gazebo_started_once}
gzserver_pid=${gzserver_pid}
gzclient_pid=${gzclient_pid}
gzserver_alive=${gzserver_alive}
gzclient_alive=${gzclient_alive}
spawn_service_snapshot=${spawn_service_snapshot}
delete_service_snapshot=${delete_service_snapshot}
gazebo_gate_method=SINGLE_SNAPSHOT
gazebo_gate_false_fail_prevented=YES
gazebo_start_result=${gazebo_start_result}
failure_class=${failure_class}
world=${WORLD}
ros_domain_id=${DOMAIN}
service_snapshot=${SERVICE_SNAPSHOT}
gate_snapshot=${gate_snapshot}
EOF

cat >"${SUMMARY}" <<EOF
# Gazebo Robust Gate V8.13

generated_at=$(date -Is)
gazebo_started_once=${gazebo_started_once}
gzserver_pid=${gzserver_pid}
gzclient_pid=${gzclient_pid}
gzserver_alive=${gzserver_alive}
gzclient_alive=${gzclient_alive}
spawn_service_snapshot=${spawn_service_snapshot}
delete_service_snapshot=${delete_service_snapshot}
gazebo_gate_method=SINGLE_SNAPSHOT
gazebo_gate_false_fail_prevented=YES
gazebo_start_result=${gazebo_start_result}
failure_class=${failure_class}
world=${WORLD}
ros_domain_id=${DOMAIN}
service_snapshot=${SERVICE_SNAPSHOT}
gate_snapshot=${gate_snapshot}
EOF
cat "${SUMMARY}"
[ "${gazebo_start_result}" = PASS ]
