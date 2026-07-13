#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
WORLD="/opt/ros/humble/share/nav2_bringup/worlds/world_only.model"
RUN_ID="$(date +%Y%m%d_%H%M%S)_gazebo_factory_variants_v4"
RUN_DIR="${ROOT}/test-log/${RUN_ID}"
LATEST="${ROOT}/test-log/latest"
SUMMARY="${LATEST}/gazebo_factory_variants_v4_summary.md"
REPORT="${ROOT}/reports/A3_gazebo_factory_variants_v4.md"

mkdir -p "${RUN_DIR}" "${ROOT}/reports"
rm -f "${LATEST}"
ln -s "${RUN_DIR}" "${LATEST}"
mkdir -p "${LATEST}/ros-log" "${LATEST}/gazebo-log"

# shellcheck disable=SC1091
source "${ROOT}/scripts/env_ground_explore_host_visual_v2.sh" >"${LATEST}/env_gazebo_factory_variants_v4.log" 2>&1 || true
export ROS_LOG_DIR="${LATEST}/ros-log"
export GAZEBO_LOG_PATH="${LATEST}/gazebo-log"

node_exists() { timeout 5 ros2 node list 2>/dev/null | grep -Fxq "$1"; }
service_exists() { timeout 5 ros2 service list 2>/dev/null | grep -Fxq "$1"; }
topic_exists() { timeout 5 ros2 topic list 2>/dev/null | grep -Fxq "$1"; }
pid_alive() { local pid="$1"; [ -n "${pid}" ] && kill -0 "${pid}" >/dev/null 2>&1; }

cleanup_gazebo() {
  pkill -f "gzserver.*world_only.model" || true
  pkill -f "gzclient" || true
  sleep 2
}

evaluate_variant() {
  local variant="$1"
  local log="${LATEST}/variant_${variant}.log"
  local pid_file="${LATEST}/variant_${variant}.pid"
  local cmd_desc="$2"
  shift 2

  cleanup_gazebo
  echo "command=${cmd_desc}" >"${LATEST}/variant_${variant}_command.txt"
  "$@" >"${log}" 2>&1 &
  local pid="$!"
  echo "${pid}" >"${pid_file}"

  local waited=0
  while [ "${waited}" -lt 35 ]; do
    if (pid_alive "${pid}" || pgrep -x gzserver >/dev/null 2>&1) && node_exists /gazebo && service_exists /spawn_entity && service_exists /delete_entity && topic_exists /clock; then
      break
    fi
    sleep 5
    waited=$((waited + 5))
  done

  local gzserver_alive gazebo_node spawn_entity_service delete_entity_service clock_topic gzclient_alive
  gzserver_alive="$(pgrep -x gzserver >/dev/null 2>&1 && echo PASS || echo FAIL)"
  gzclient_alive="$(pgrep -x gzclient >/dev/null 2>&1 && echo PASS || echo FAIL)"
  gazebo_node="$(node_exists /gazebo && echo PASS || echo FAIL)"
  spawn_entity_service="$(service_exists /spawn_entity && echo PASS || echo FAIL)"
  delete_entity_service="$(service_exists /delete_entity && echo PASS || echo FAIL)"
  clock_topic="$(topic_exists /clock && echo PASS || echo FAIL)"

  {
    echo "gzserver_alive=${gzserver_alive}"
    echo "gzclient_alive=${gzclient_alive}"
    echo "gazebo_node=${gazebo_node}"
    echo "spawn_entity_service=${spawn_entity_service}"
    echo "delete_entity_service=${delete_entity_service}"
    echo "clock_topic=${clock_topic}"
    echo "getifaddrs_error=$(grep -qiE 'getifaddrs|getifaddres|Unable to get local interface addresses' "${log}" 2>/dev/null && echo YES || echo NO)"
    echo "exit_255=$(grep -qiE 'exit code 255|process has died.*255' "${log}" 2>/dev/null && echo YES || echo NO)"
    echo "plugin_load_error=$(grep -qiE 'Failed to load plugin|Could not load|libgazebo_ros' "${log}" 2>/dev/null && echo YES || echo NO)"
  } >"${LATEST}/variant_${variant}_summary.env"

  if [ "${gzserver_alive}" = "PASS" ] && [ "${gazebo_node}" = "PASS" ] && [ "${spawn_entity_service}" = "PASS" ] && [ "${delete_entity_service}" = "PASS" ] && [ "${clock_topic}" = "PASS" ]; then
    echo PASS
  else
    echo FAIL
  fi
}

variant_1_gzserver_plugins="$(evaluate_variant 1 "gzserver plugins" gzserver --verbose -s libgazebo_ros_init.so -s libgazebo_ros_factory.so "${WORLD}")"
variant_2_gazebo_plugins="$(evaluate_variant 2 "gazebo plugins" gazebo --verbose -s libgazebo_ros_init.so -s libgazebo_ros_factory.so "${WORLD}")"

variant_3_gazebo_ros_launch=MISSING
if ros2 launch gazebo_ros gazebo.launch.py --show-args >/dev/null 2>&1; then
  variant_3_gazebo_ros_launch="$(evaluate_variant 3 "ros2 launch gazebo_ros gazebo.launch.py" ros2 launch gazebo_ros gazebo.launch.py world:="${WORLD}" verbose:=true)"
fi

best_factory_variant=NONE
if [ "${variant_1_gzserver_plugins}" = "PASS" ]; then
  best_factory_variant=1
elif [ "${variant_2_gazebo_plugins}" = "PASS" ]; then
  best_factory_variant=2
elif [ "${variant_3_gazebo_ros_launch}" = "PASS" ]; then
  best_factory_variant=3
fi

root_cause="No tested Gazebo factory launch exposed /spawn_entity."
[ "${best_factory_variant}" != "NONE" ] && root_cause="Factory variant ${best_factory_variant} exposes /gazebo, /spawn_entity, /delete_entity, and /clock."

cat >"${SUMMARY}" <<EOF
# Gazebo Factory Variants v4 Summary

Generated: $(date -Is)
run_id=${RUN_ID}

variant_1_gzserver_plugins=${variant_1_gzserver_plugins}
variant_2_gazebo_plugins=${variant_2_gazebo_plugins}
variant_3_gazebo_ros_launch=${variant_3_gazebo_ros_launch}
best_factory_variant=${best_factory_variant}
root_cause=${root_cause}
EOF

cat >"${REPORT}" <<EOF
# A3 Gazebo Factory Variants v4

Generated: $(date -Is)

$(cat "${SUMMARY}")

variant_1_details=${LATEST}/variant_1_summary.env
variant_2_details=${LATEST}/variant_2_summary.env
variant_3_details=${LATEST}/variant_3_summary.env
EOF

cat "${SUMMARY}"
