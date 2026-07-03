#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LATEST="${ROOT}/test-log/latest"
FAST_LOG="${LATEST}/rmw_transport_probe_fastdds.log"
CYCLONE_LOG="${LATEST}/rmw_transport_probe_cyclone.log"
SUMMARY="${LATEST}/rmw_visual_transport_probe.md"
REPORT="${ROOT}/reports/W2_rmw_transport_probe.md"

mkdir -p "${LATEST}" "${ROOT}/reports"

check_log_has() {
  local pattern="$1"
  local file="$2"
  grep -Eiq "${pattern}" "${file}" 2>/dev/null && echo "YES" || echo "NO"
}

run_fastdds_probe() {
  : >"${FAST_LOG}"
  {
    echo "profile=FAST_DDS_UDP_ONLY"
    echo "start_time=$(date -Is)"
    # shellcheck disable=SC1091
    source "${ROOT}/scripts/env_ground_explore_clean_visual.sh"
    export RMW_IMPLEMENTATION=rmw_fastrtps_cpp
    export FASTRTPS_DEFAULT_PROFILES_FILE="${ROOT}/config/fastdds_udp_only.xml"
    export RMW_FASTRTPS_USE_QOS_FROM_XML=1
    env | grep -E "ROS|RMW|FAST|GAZEBO|AMENT|CMAKE|TURTLEBOT|DISPLAY|XDG" || true
    timeout 10 ros2 topic list || true
    timeout 10 ros2 node list || true
    timeout 20 gzserver --verbose -s libgazebo_ros_init.so -s libgazebo_ros_factory.so || true
    echo "end_time=$(date -Is)"
  } >>"${FAST_LOG}" 2>&1
}

run_cyclone_probe() {
  : >"${CYCLONE_LOG}"
  {
    echo "profile=CYCLONEDDS"
    echo "start_time=$(date -Is)"
    # shellcheck disable=SC1091
    GROUND_EXPLORE_VISUAL_RMW=rmw_cyclonedds_cpp source "${ROOT}/scripts/env_ground_explore_clean_visual.sh"
    export RMW_IMPLEMENTATION=rmw_cyclonedds_cpp
    env | grep -E "ROS|RMW|CYCLONE|GAZEBO|AMENT|CMAKE|TURTLEBOT|DISPLAY|XDG" || true
    timeout 10 ros2 topic list || true
    timeout 10 ros2 node list || true
    timeout 20 gzserver --verbose -s libgazebo_ros_init.so -s libgazebo_ros_factory.so || true
    echo "end_time=$(date -Is)"
  } >>"${CYCLONE_LOG}" 2>&1
}

run_fastdds_probe

cyclone_available="FAIL"
if (source /opt/ros/humble/setup.bash >/dev/null 2>&1 && ros2 pkg prefix rmw_cyclonedds_cpp >/dev/null 2>&1); then
  cyclone_available="PASS"
  run_cyclone_probe
else
  {
    echo "profile=CYCLONEDDS"
    echo "cyclone_available=FAIL"
    echo "rmw_cyclonedds_cpp package not found"
  } >"${CYCLONE_LOG}"
fi

fastdds_udp_only_shm_error="$(check_log_has "RTPS_TRANSPORT_SHM|open_and_lock_file|Failed init_port" "${FAST_LOG}")"
fastdds_udp_only_gzserver="FAIL"
if ! grep -Eiq "Segmentation fault|exit code 255|RTPS_TRANSPORT_SHM|open_and_lock_file|Failed init_port|Transport.*Error|Operation not permitted" "${FAST_LOG}" 2>/dev/null; then
  fastdds_udp_only_gzserver="PASS"
fi

cyclone_shm_error="$(check_log_has "RTPS_TRANSPORT_SHM|open_and_lock_file|Failed init_port" "${CYCLONE_LOG}")"
cyclone_gzserver="FAIL"
if [ "${cyclone_available}" = "PASS" ] && ! grep -Eiq "Segmentation fault|exit code 255|RTPS_TRANSPORT_SHM|open_and_lock_file|Failed init_port|Transport.*Error|Operation not permitted" "${CYCLONE_LOG}" 2>/dev/null; then
  cyclone_gzserver="PASS"
fi

selected_visual_rmw="UNKNOWN"
if [ "${fastdds_udp_only_shm_error}" = "NO" ] && [ "${fastdds_udp_only_gzserver}" = "PASS" ]; then
  selected_visual_rmw="FAST_DDS_UDP_ONLY"
elif [ "${cyclone_available}" = "PASS" ] && [ "${cyclone_shm_error}" = "NO" ] && [ "${cyclone_gzserver}" = "PASS" ]; then
  selected_visual_rmw="CYCLONEDDS"
elif [ "${fastdds_udp_only_shm_error}" = "NO" ]; then
  selected_visual_rmw="FAST_DDS_UDP_ONLY"
fi

root_cause="FastDDS UDP-only avoided SHM errors; use it for visual launch."
if [ "${selected_visual_rmw}" = "UNKNOWN" ]; then
  root_cause="No transport profile fully passed the bounded probe in this shell; prefer running the clean visual startup on the host display and inspect the generated logs."
fi

cat >"${SUMMARY}" <<EOF
# RMW Visual Transport Probe

Generated: $(date -Is)

fastdds_udp_only_shm_error=${fastdds_udp_only_shm_error}
fastdds_udp_only_gzserver=${fastdds_udp_only_gzserver}
cyclone_available=${cyclone_available}
cyclone_shm_error=${cyclone_shm_error}
cyclone_gzserver=${cyclone_gzserver}
selected_visual_rmw=${selected_visual_rmw}
root_cause=${root_cause}

fastdds_log=${FAST_LOG}
cyclone_log=${CYCLONE_LOG}
EOF

cat >"${ROOT}/config/selected_visual_rmw.env" <<EOF
selected_visual_rmw=${selected_visual_rmw}
EOF

cat >"${REPORT}" <<EOF
# W2 RMW Transport Probe

Generated: $(date -Is)

fastdds_udp_only_shm_error=${fastdds_udp_only_shm_error}
fastdds_udp_only_gzserver=${fastdds_udp_only_gzserver}
cyclone_available=${cyclone_available}
cyclone_shm_error=${cyclone_shm_error}
cyclone_gzserver=${cyclone_gzserver}
selected_visual_rmw=${selected_visual_rmw}
root_cause=${root_cause}

The probe writes bounded logs to:

- ${FAST_LOG}
- ${CYCLONE_LOG}
EOF

cat "${SUMMARY}"
