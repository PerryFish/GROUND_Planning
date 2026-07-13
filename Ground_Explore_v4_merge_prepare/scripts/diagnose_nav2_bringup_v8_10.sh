#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
RUN_DIR="${GROUND_EXPLORE_RUN_DIR:-${ROOT}/test-log/latest}"
while [ "$#" -gt 0 ]; do
  case "$1" in
    --run-dir) RUN_DIR="$2"; shift 2 ;;
    *) shift ;;
  esac
done
if [ -L "${RUN_DIR}" ]; then RUN_DIR="$(readlink -f "${RUN_DIR}")"; fi
mkdir -p "${RUN_DIR}/logs" "${RUN_DIR}/snapshots"
OUT="${RUN_DIR}/nav2_diagnosis_v8_10.md"
ENV_OUT="${RUN_DIR}/nav2_diagnosis_v8_10.env"
LOG="${RUN_DIR}/logs/nav2_launch_v8_10.log"

run_block() {
  local title="$1"; shift
  {
    echo
    echo "## ${title}"
    echo '```'
    timeout 8 "$@" 2>&1 || true
    echo '```'
  } >>"${OUT}"
}

grep_count() {
  local pattern="$1"
  grep -Eic "${pattern}" "${LOG}" 2>/dev/null || echo 0
}

cat >"${OUT}" <<EOF
# Nav2 Bringup Diagnosis V8.10

generated_at=$(date -Is)
run_dir=${RUN_DIR}
ros_domain_id=${ROS_DOMAIN_ID:-UNKNOWN}
ground_explore_ros_domain_id=${GROUND_EXPLORE_ROS_DOMAIN_ID:-UNKNOWN}
EOF

run_block "ps nav2" bash -lc "ps -ef | grep -E 'nav2|controller_server|planner_server|bt_navigator|lifecycle_manager' | grep -v grep"
run_block "ros2 node list" ros2 node list
run_block "ros2 lifecycle nodes" ros2 lifecycle nodes
for node in /controller_server /planner_server /bt_navigator; do
  run_block "ros2 lifecycle get ${node}" ros2 lifecycle get "${node}"
done
run_block "ros2 action list" ros2 action list
run_block "ros2 topic list" ros2 topic list
run_block "ros2 service list" ros2 service list
run_block "controller params" ros2 param list /controller_server
run_block "controller robot_base_frame" ros2 param get /controller_server robot_base_frame
run_block "local costmap robot_base_frame" ros2 param get /local_costmap/local_costmap robot_base_frame
run_block "global costmap robot_base_frame" ros2 param get /global_costmap/global_costmap robot_base_frame

{
  echo
  echo "## nav2_launch_v8_10.log ERROR WARN FATAL"
  echo '```'
  grep -Ein 'ERROR|WARN|FATAL' "${LOG}" 2>/dev/null | tail -200 || true
  echo '```'
  echo
  echo "## costmap and TF errors"
  echo '```'
  grep -Ein 'Robot is out of bounds|Sensor origin|out of map bounds|Timed out waiting for transform|Invalid frame ID|Lookup would require extrapolation|No critics defined for FollowPath|Couldn.t load critics|controller_server process has died|Failed to bring up all requested nodes|already been added to an executor|parameter|plugin|critics|DWB|robot_base_frame' "${LOG}" 2>/dev/null | tail -300 || true
  echo '```'
} >>"${OUT}"

error_count="$(grep_count 'ERROR|FATAL')"
warn_count="$(grep_count 'WARN')"
costmap_out_of_bounds_count="$(grep_count 'Robot is out of bounds|Sensor origin|out of map bounds')"
tf_error_count="$(grep_count 'Timed out waiting for transform|Invalid frame ID|Lookup would require extrapolation')"
parameter_error_count="$(grep_count 'parameter|robot_base_frame|global_frame')"
critics_missing_count="$(grep_count 'No critics defined for FollowPath|Couldn.t load critics')"
controller_server_died_count="$(grep_count 'controller_server process has died|process.*controller_server.*died')"
cat >"${ENV_OUT}" <<EOF
nav2_diagnosis=PASS
error_count=${error_count}
warn_count=${warn_count}
costmap_out_of_bounds_count=${costmap_out_of_bounds_count}
tf_error_count=${tf_error_count}
parameter_error_count=${parameter_error_count}
critics_missing_count=${critics_missing_count}
controller_server_died_count=${controller_server_died_count}
diagnosis_file=${OUT}
EOF
cat "${ENV_OUT}"
exit 0
