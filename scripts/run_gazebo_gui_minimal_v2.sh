#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LATEST="${ROOT}/test-log/latest"
LOG="${LATEST}/gazebo_gui_minimal_v2.log"
PID_FILE="${LATEST}/gazebo_gui_minimal_v2.pid"
SUMMARY="${LATEST}/gazebo_gui_minimal_v2_summary.md"
REPORT="${ROOT}/reports/H2_gazebo_gui_minimal_v2.md"
WORLD="/opt/ros/humble/share/nav2_bringup/worlds/world_only.model"

mkdir -p "${LATEST}" "${ROOT}/reports"
# shellcheck disable=SC1091
source "${ROOT}/scripts/env_ground_explore_host_visual_v2.sh" >"${LATEST}/host_visual_v2_env_for_gazebo_minimal.log" 2>&1 || true

pkill -x "gzserver" || true
pkill -x "gzclient" || true
pkill -f "/usr/bin/gazebo" || true
pkill -f "gazebo --verbose" || true
sleep 2

gazebo --verbose "${WORLD}" >"${LOG}" 2>&1 &
GAZEBO_PID=$!
echo "${GAZEBO_PID}" >"${PID_FILE}"

sleep 30

gzserver_alive="$(pgrep -af "gzserver" >/dev/null 2>&1 && echo PASS || echo FAIL)"
gzclient_alive="$(pgrep -af "gzclient|gazebo" >/dev/null 2>&1 && echo PASS || echo FAIL)"
gzserver_exit_255="$(grep -Eiq "exit code 255|process has died.*gzserver" "${LOG}" && echo YES || echo NO)"
gazebo_segfault="NO"
if ! ps -p "${GAZEBO_PID}" >/dev/null 2>&1; then
  wait "${GAZEBO_PID}" >/dev/null 2>&1
  rc=$?
  [ "${rc}" = "139" ] && gazebo_segfault="YES"
fi
grep -Eiq "segmentation fault|segfault|core dumped|段错误" "${LOG}" && gazebo_segfault="YES"
fastdds_shm_error="$(grep -Eiq "RTPS_TRANSPORT_SHM|open_and_lock_file|Failed init_port" "${LOG}" && echo YES || echo NO)"
getifaddrs_error="$(grep -Eiq "getifaddrs|getifaddres" "${LOG}" && echo YES || echo NO)"

gazebo_gui_minimal_v2="FAIL"
root_cause="Gazebo GUI minimal did not keep both gzserver and gzclient alive."
if [ "${gzserver_alive}" = "PASS" ] && [ "${gzclient_alive}" = "PASS" ] && [ "${gzserver_exit_255}" = "NO" ] && [ "${gazebo_segfault}" = "NO" ]; then
  gazebo_gui_minimal_v2="PASS"
  root_cause="Gazebo GUI minimal is stable for the bounded 30 second check."
fi

cat >"${SUMMARY}" <<EOF
# Gazebo GUI Minimal v2 Summary

Generated: $(date -Is)

gzserver_alive=${gzserver_alive}
gzclient_alive=${gzclient_alive}
gzserver_exit_255=${gzserver_exit_255}
gazebo_segfault=${gazebo_segfault}
fastdds_shm_error=${fastdds_shm_error}
getifaddrs_error=${getifaddrs_error}
gazebo_gui_minimal_v2=${gazebo_gui_minimal_v2}
root_cause=${root_cause}
EOF

cat >"${REPORT}" <<EOF
# H2 Gazebo GUI Minimal v2

Generated: $(date -Is)

$(cat "${SUMMARY}")

log=${LOG}
pid_file=${PID_FILE}
EOF

cat "${SUMMARY}"
