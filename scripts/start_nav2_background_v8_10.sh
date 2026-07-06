#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
RUN_DIR="${GROUND_EXPLORE_RUN_DIR:-${ROOT}/test-log/latest}"
PARAMS_FILE=""
BASE_FRAME="${NAV2_BASE_FRAME:-base_link}"
OUTPUT_ENV=""
while [ "$#" -gt 0 ]; do
  case "$1" in
    --run-dir) RUN_DIR="$2"; shift 2 ;;
    --params-file) PARAMS_FILE="$2"; shift 2 ;;
    --base-frame) BASE_FRAME="$2"; shift 2 ;;
    --output-env) OUTPUT_ENV="$2"; shift 2 ;;
    *) shift ;;
  esac
done
if [ -L "${RUN_DIR}" ]; then RUN_DIR="$(readlink -f "${RUN_DIR}")"; fi
[ -n "${OUTPUT_ENV}" ] || OUTPUT_ENV="${RUN_DIR}/nav2_process_v8_10.env"
mkdir -p "${RUN_DIR}/logs"
SUMMARY="${RUN_DIR}/start_nav2_background_v8_10.md"
LOG="${RUN_DIR}/logs/nav2_launch_v8_10.log"

write_summary() {
  local status="$1" pid="${2:-NONE}" alive="${3:-NO}" rc="${4:-0}" failure="${5:-NONE}"
  cat >"${OUTPUT_ENV}" <<EOF
NAV2_LAUNCH_PID=${pid}
nav2_launch_pid=${pid}
nav2_launch_alive=${alive}
nav2_background_start=${status}
params_file=${PARAMS_FILE:-NONE}
nav2_base_frame=${BASE_FRAME}
ros_domain_id=${ROS_DOMAIN_ID:-UNKNOWN}
return_code=${rc}
failure_class=${failure}
EOF
  cat >"${SUMMARY}" <<EOF
nav2_background_start=${status}
nav2_launch_pid=${pid}
nav2_launch_alive=${alive}
params_file=${PARAMS_FILE:-NONE}
nav2_base_frame=${BASE_FRAME}
ros_domain_id=${ROS_DOMAIN_ID:-UNKNOWN}
log=${LOG}
failure_class=${failure}
EOF
  cat "${SUMMARY}"
}

if [ -z "${PARAMS_FILE}" ] || [ ! -r "${PARAMS_FILE}" ]; then
  write_summary FAIL NONE NO 2
  exit 2
fi
if [ -n "${GROUND_EXPLORE_ROS_DOMAIN_ID:-}" ] && [ "${ROS_DOMAIN_ID:-}" != "${GROUND_EXPLORE_ROS_DOMAIN_ID}" ]; then
  write_summary FAIL NONE NO 2
  exit 2
fi

ros2 launch nav2_bringup navigation_launch.py \
  use_sim_time:=True \
  autostart:=True \
  params_file:="${PARAMS_FILE}" \
  >"${LOG}" 2>&1 &
pid="$!"
echo "${pid}" >"${RUN_DIR}/nav2_launch_v8_10.pid"

alive=NO
nodes_seen=NO
for _ in $(seq 1 10); do
  if kill -0 "${pid}" >/dev/null 2>&1; then
    alive=YES
    if timeout 4 ros2 node list 2>/dev/null | grep -Eq 'controller_server|planner_server|bt_navigator|lifecycle_manager_navigation|nav2'; then
      nodes_seen=YES
      break
    fi
  else
    alive=NO
    break
  fi
  if grep -Eiq 'No critics defined for FollowPath|Couldn.t load critics' "${LOG}" 2>/dev/null; then
    write_summary FAIL "${pid}" "${alive}" 10 NAV2_CONTROLLER_CRITICS_MISSING
    exit 10
  fi
  sleep 1
done

if [ "${alive}" = "YES" ]; then
  {
    echo "nav2_nodes_seen=${nodes_seen}"
    timeout 5 ros2 node list 2>/dev/null || true
  } >"${RUN_DIR}/nav2_nodes_after_background_start_v8_10.txt"
  if grep -Eiq 'No critics defined for FollowPath|Couldn.t load critics' "${LOG}" 2>/dev/null; then
    write_summary FAIL "${pid}" YES 10 NAV2_CONTROLLER_CRITICS_MISSING
    exit 10
  fi
  write_summary PASS "${pid}" YES 0 NONE
  exit 0
fi

write_summary FAIL "${pid}" NO 10 NAV2_LAUNCH_DIED
exit 10
