#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
RUN_DIR="${GROUND_EXPLORE_RUN_DIR:-${ROOT}/test-log/latest}"
REASON="manual"
while [ "$#" -gt 0 ]; do
  case "$1" in
    --run-dir) RUN_DIR="$2"; shift 2 ;;
    --reason) REASON="$2"; shift 2 ;;
    *) shift ;;
  esac
done
if [ -L "${RUN_DIR}" ]; then RUN_DIR="$(readlink -f "${RUN_DIR}")"; fi
mkdir -p "${RUN_DIR}/logs"
LOG="${RUN_DIR}/clear_costmaps_v8_10_events.log"
services="
/global_costmap/clear_entirely_global_costmap
/local_costmap/clear_entirely_local_costmap
/clear_entirely_global_costmap
/clear_entirely_local_costmap
"
found=0
cleared=0
{
  echo "event_time=$(date -Is) reason=${REASON}"
  timeout 5 ros2 service list 2>/dev/null || true
} >>"${LOG}"
for srv in ${services}; do
  if timeout 4 ros2 service list 2>/dev/null | grep -Fxq "${srv}"; then
    found=$((found + 1))
    if timeout 8 ros2 service call "${srv}" nav2_msgs/srv/ClearEntireCostmap "{}" >>"${LOG}" 2>&1; then
      cleared=$((cleared + 1))
    fi
  fi
done
status=PARTIAL
[ "${cleared}" -gt 0 ] && status=PASS
{
  echo "clear_costmaps_status=${status}"
  echo "services_found=${found}"
  echo "services_cleared=${cleared}"
} >>"${LOG}"
echo "clear_costmaps_status=${status}"
[ "${status}" = PASS ] && exit 0 || exit 0
