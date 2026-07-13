#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
RUN_DIR="${GROUND_EXPLORE_RUN_DIR:-${ROOT}/test-log/latest}"
PARAMS_FILE=""
BASE_FRAME="${NAV2_BASE_FRAME:-base_link}"
MODE="autostart_manager"
OUTPUT_ENV=""
while [ "$#" -gt 0 ]; do
  case "$1" in
    --run-dir) RUN_DIR="$2"; shift 2 ;;
    --params-file) PARAMS_FILE="$2"; shift 2 ;;
    --base-frame) BASE_FRAME="$2"; shift 2 ;;
    --mode) MODE="$2"; shift 2 ;;
    --output-env) OUTPUT_ENV="$2"; shift 2 ;;
    *) shift ;;
  esac
done
if [ -L "${RUN_DIR}" ]; then RUN_DIR="$(readlink -f "${RUN_DIR}")"; fi
[ -n "${OUTPUT_ENV}" ] || OUTPUT_ENV="${RUN_DIR}/nav2_process_v8_11.env"
mkdir -p "${RUN_DIR}/logs"
SUMMARY="${RUN_DIR}/start_nav2_single_owner_v8_11.md"
LOG="${RUN_DIR}/logs/nav2_launch_v8_11.log"

write_summary() {
  local status="$1" pid="${2:-NONE}" alive="${3:-NO}" failure="${4:-NONE}" nodes="${5:-UNKNOWN}"
  cat >"${OUTPUT_ENV}" <<EOF
NAV2_LAUNCH_PID=${pid}
nav2_launch_pid=${pid}
nav2_launch_alive=${alive}
nav2_nodes_seen=${nodes}
nav2_background_start=${status}
nav2_autostart_manager_start=${status}
nav2_lifecycle_owner=lifecycle_manager_navigation
nav2_autostart=True
manual_lifecycle_transition_allowed=NO
params_file=${PARAMS_FILE:-NONE}
nav2_base_frame=${BASE_FRAME}
failure_class=${failure}
EOF
  cat >"${SUMMARY}" <<EOF
nav2_lifecycle_owner=lifecycle_manager_navigation
nav2_autostart=True
manual_lifecycle_transition_allowed=NO
nav2_launch_pid=${pid}
nav2_launch_alive=${alive}
nav2_nodes_seen=${nodes}
nav2_autostart_manager_start=${status}
failure_class=${failure}
log=${LOG}
EOF
  cat "${SUMMARY}"
}

if [ "${MODE}" != "autostart_manager" ] || [ -z "${PARAMS_FILE}" ] || [ ! -r "${PARAMS_FILE}" ]; then
  write_summary FAIL NONE NO NAV2_START_ARGUMENT_ERROR NO
  exit 2
fi
ros2 launch nav2_bringup navigation_launch.py use_sim_time:=True autostart:=True params_file:="${PARAMS_FILE}" >"${LOG}" 2>&1 &
pid="$!"
echo "${pid}" >"${RUN_DIR}/nav2_launch_v8_11.pid"
alive=NO
nodes_seen=NO
for _ in $(seq 1 10); do
  if kill -0 "${pid}" >/dev/null 2>&1; then
    alive=YES
    timeout 4 ros2 node list 2>/dev/null | grep -Eq 'controller_server|planner_server|bt_navigator|lifecycle_manager_navigation' && nodes_seen=YES && break
  else
    alive=NO
    break
  fi
  sleep 1
done
[ "${alive}" = YES ] && [ "${nodes_seen}" = YES ] && write_summary PASS "${pid}" YES NONE YES && exit 0
if [ "${alive}" = YES ]; then
  write_summary FAIL "${pid}" YES NAV2_AUTOSTART_OBSERVE_FAIL NO
  exit 10
fi
write_summary FAIL "${pid}" NO NAV2_LAUNCH_DIED "${nodes_seen}"
exit 10
