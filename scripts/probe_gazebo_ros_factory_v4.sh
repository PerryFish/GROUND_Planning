#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
WORLD="/opt/ros/humble/share/nav2_bringup/worlds/world_only.model"
RUN_ID="$(date +%Y%m%d_%H%M%S)_gazebo_factory_probe_v4"
RUN_DIR="${ROOT}/test-log/${RUN_ID}"
LATEST="${ROOT}/test-log/latest"
SUMMARY="${LATEST}/gazebo_factory_probe_v4_summary.md"
REPORT="${ROOT}/reports/A2_gazebo_ros_factory_probe_v4.md"

mkdir -p "${RUN_DIR}" "${ROOT}/reports"
rm -f "${LATEST}"
ln -s "${RUN_DIR}" "${LATEST}"
mkdir -p "${LATEST}/ros-log" "${LATEST}/gazebo-log"

# shellcheck disable=SC1091
source "${ROOT}/scripts/env_ground_explore_host_visual_v2.sh" >"${LATEST}/env_gazebo_factory_probe_v4.log" 2>&1 || true
export ROS_LOG_DIR="${LATEST}/ros-log"
export GAZEBO_LOG_PATH="${LATEST}/gazebo-log"

node_exists() { timeout 5 ros2 node list 2>/dev/null | grep -Fxq "$1"; }
service_exists() { timeout 5 ros2 service list 2>/dev/null | grep -Fxq "$1"; }
topic_exists() { timeout 5 ros2 topic list 2>/dev/null | grep -Fxq "$1"; }
pid_alive() { local pid="$1"; [ -n "${pid}" ] && kill -0 "${pid}" >/dev/null 2>&1; }

wait_factory() {
  local waited=0
  while [ "${waited}" -lt 45 ]; do
    if pid_alive "${GZSERVER_PID:-}" && node_exists /gazebo && service_exists /spawn_entity && service_exists /delete_entity && topic_exists /clock; then
      return 0
    fi
    sleep 3
    waited=$((waited + 3))
  done
  return 1
}

pkill -f "gzserver.*world_only.model" || true
pkill -f "gzclient" || true
pkill -f "spawn_entity.py" || true
sleep 2

gzserver --verbose -s libgazebo_ros_init.so -s libgazebo_ros_factory.so "${WORLD}" \
  >"${LATEST}/gazebo_factory_probe_gzserver.log" 2>&1 &
GZSERVER_PID="$!"
echo "${GZSERVER_PID}" >"${LATEST}/gazebo_factory_probe_gzserver.pid"

wait_factory || true

gzserver_alive="$(pid_alive "${GZSERVER_PID}" && echo PASS || echo FAIL)"
gazebo_node="$(node_exists /gazebo && echo PASS || echo FAIL)"
spawn_entity_service="$(service_exists /spawn_entity && echo PASS || echo FAIL)"
delete_entity_service="$(service_exists /delete_entity && echo PASS || echo FAIL)"
clock_topic="$(topic_exists /clock && echo PASS || echo FAIL)"
gzclient_alive="NOT_STARTED"

factory_ready=FAIL
if [ "${gzserver_alive}" = "PASS" ] && [ "${gazebo_node}" = "PASS" ] && [ "${spawn_entity_service}" = "PASS" ] && [ "${delete_entity_service}" = "PASS" ] && [ "${clock_topic}" = "PASS" ]; then
  factory_ready=PASS
fi

if [ "${factory_ready}" = "PASS" ]; then
  gzclient --verbose >"${LATEST}/gazebo_factory_probe_gzclient.log" 2>&1 &
  GZCLIENT_PID="$!"
  echo "${GZCLIENT_PID}" >"${LATEST}/gazebo_factory_probe_gzclient.pid"
  sleep 10
  gzclient_alive="$(pid_alive "${GZCLIENT_PID}" && echo PASS || echo FAIL)"
fi

gzserver_exit_255=NO
grep -qiE "exit code 255|process has died.*255" "${LATEST}/gazebo_factory_probe_gzserver.log" 2>/dev/null && gzserver_exit_255=YES
getifaddrs_error=NO
grep -qiE "getifaddrs|getifaddres|Unable to get local interface addresses" "${LATEST}/gazebo_factory_probe_gzserver.log" 2>/dev/null && getifaddrs_error=YES
fastdds_shm_error=NO
grep -qiE "RTPS_TRANSPORT_SHM|open_and_lock_file" "${LATEST}/gazebo_factory_probe_gzserver.log" 2>/dev/null && fastdds_shm_error=YES

gazebo_factory_probe_v4=FAIL
root_cause="Gazebo ROS factory did not expose /gazebo, /spawn_entity, /delete_entity, and /clock."
if [ "${factory_ready}" = "PASS" ] && [ "${gzclient_alive}" = "PASS" ]; then
  gazebo_factory_probe_v4=PASS
  root_cause="Gazebo ROS factory and optional GUI client are available."
elif [ "${factory_ready}" = "PASS" ]; then
  gazebo_factory_probe_v4=PASS_HEADLESS_FACTORY_GUI_OPTIONAL
  root_cause="Gazebo ROS factory is available; gzclient is optional and did not stay alive."
fi

cat >"${SUMMARY}" <<EOF
# Gazebo ROS Factory Probe v4 Summary

Generated: $(date -Is)
run_id=${RUN_ID}

gzserver_alive=${gzserver_alive}
gazebo_node=${gazebo_node}
spawn_entity_service=${spawn_entity_service}
delete_entity_service=${delete_entity_service}
clock_topic=${clock_topic}
gzclient_alive=${gzclient_alive}
gzserver_exit_255=${gzserver_exit_255}
getifaddrs_error=${getifaddrs_error}
fastdds_shm_error=${fastdds_shm_error}
gazebo_factory_probe_v4=${gazebo_factory_probe_v4}
root_cause=${root_cause}
EOF

cat >"${REPORT}" <<EOF
# A2 Gazebo ROS Factory Probe v4

Generated: $(date -Is)

$(cat "${SUMMARY}")

gzserver_log=${LATEST}/gazebo_factory_probe_gzserver.log
gzclient_log=${LATEST}/gazebo_factory_probe_gzclient.log
env_log=${LATEST}/env_gazebo_factory_probe_v4.log

Interpretation:
- Stage A hard pass is gzserver plus /gazebo, /spawn_entity, /delete_entity, and /clock.
- gzclient is treated as optional. A failing GUI client does not block spawn if the factory services exist.
EOF

cat "${SUMMARY}"
