#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
OUT="${ROOT}/reports/real_robot/P1_REAL_ROBOT_TOPIC_AUDIT_RUNTIME.md"
mkdir -p "${ROOT}/reports/real_robot"

timestamp() { date -Is; }
has_cmd() { command -v "$1" >/dev/null 2>&1; }

run_ros() {
  timeout "$1" "${@:2}" 2>&1 || true
}

topic_exists() {
  local topic="$1"
  printf '%s\n' "${TOPICS}" | grep -Fxq "${topic}"
}

topic_type() {
  local topic="$1"
  if topic_exists "${topic}"; then
    run_ros 5 ros2 topic type "${topic}" | sed -n '1p'
  else
    echo "NOT_FOUND"
  fi
}

topic_info() {
  local topic="$1"
  if topic_exists "${topic}"; then
    run_ros 5 ros2 topic info "${topic}" | tr '\n' ';' | sed 's/[[:space:]][[:space:]]*/ /g'
  else
    echo "NOT_FOUND"
  fi
}

topic_hz() {
  local topic="$1"
  if topic_exists "${topic}"; then
    run_ros 5 ros2 topic hz "${topic}" | sed -n '1,6p' | tr '\n' ';' | sed 's/[[:space:]][[:space:]]*/ /g'
  else
    echo "NOT_FOUND"
  fi
}

yesno_topic() {
  topic_exists "$1" && echo YES || echo NO
}

ROS2_CLI=YES
if ! has_cmd ros2; then
  ROS2_CLI=NO
  TOPICS=""
  NODES=""
  SERVICES=""
  ACTIONS=""
else
  TOPICS="$(run_ros 6 ros2 topic list)"
  NODES="$(run_ros 6 ros2 node list)"
  SERVICES="$(run_ros 6 ros2 service list)"
  ACTIONS="$(run_ros 6 ros2 action list)"
fi

graph_running=YES
if [ "${ROS2_CLI}" = "NO" ]; then
  graph_running=NO
elif [ -z "$(printf '%s\n%s\n%s\n%s\n' "${TOPICS}" "${NODES}" "${SERVICES}" "${ACTIONS}" | awk 'NF{print; exit}')" ]; then
  graph_running=NO
fi

scan_topic_found="$(yesno_topic /scan)"
odom_topic_found="$(yesno_topic /odom)"
tf_topic_found="$(yesno_topic /tf)"
tf_static_topic_found="$(yesno_topic /tf_static)"
cmd_vel_topic_found=NO
cmd_vel_topic="/cmd_vel"
if topic_exists /cmd_vel; then
  cmd_vel_topic_found=YES
  cmd_vel_topic="/cmd_vel"
elif topic_exists /cmd_vel_nav; then
  cmd_vel_topic_found=YES
  cmd_vel_topic="/cmd_vel_nav"
fi
imu_topic_found="$(topic_exists /imu && echo YES || echo OPTIONAL_MISSING)"
map_topic_found="$(topic_exists /map && echo YES || echo OPTIONAL_MISSING)"

scan_type="$(topic_type /scan)"
odom_type="$(topic_type /odom)"
cmd_vel_type="$(topic_type "${cmd_vel_topic}")"

scan_type_ok=NO
odom_type_ok=NO
cmd_vel_type_ok=NO
[ "${scan_type}" = "sensor_msgs/msg/LaserScan" ] && scan_type_ok=YES
[ "${odom_type}" = "nav_msgs/msg/Odometry" ] && odom_type_ok=YES
[ "${cmd_vel_type}" = "geometry_msgs/msg/Twist" ] && cmd_vel_type_ok=YES

real_robot_connected=UNKNOWN
dry_run_result=FAIL
if [ "${graph_running}" = "NO" ]; then
  real_robot_connected=NO
  dry_run_result=NOT_RUNNING
elif [ "${scan_topic_found}" = "YES" ] && [ "${odom_topic_found}" = "YES" ]; then
  real_robot_connected=YES
fi

if [ "${graph_running}" = "YES" ]; then
  if [ "${scan_topic_found}" = "YES" ] && [ "${odom_topic_found}" = "YES" ] && [ "${tf_topic_found}" = "YES" ] && [ "${tf_static_topic_found}" = "YES" ] && [ "${cmd_vel_topic_found}" = "YES" ] && [ "${scan_type_ok}" = "YES" ] && [ "${odom_type_ok}" = "YES" ] && [ "${cmd_vel_type_ok}" = "YES" ]; then
    dry_run_result=PASS
  elif [ "${scan_topic_found}" = "YES" ] || [ "${odom_topic_found}" = "YES" ] || [ "${tf_topic_found}" = "YES" ]; then
    dry_run_result=PARTIAL
  else
    dry_run_result=FAIL
  fi
fi

cat >"${OUT}" <<EOF
# P1 Real Robot Topic Audit Runtime

generated_at=$(timestamp)
root=${ROOT}

GROUND_EXPLORE_V4_P1_REAL_ROBOT_TOPIC_AUDIT_RUNTIME
ros2_cli=${ROS2_CLI}
graph_running=${graph_running}
real_robot_connected=${real_robot_connected}
cmd_vel_published=NO
scan_topic_found=${scan_topic_found}
odom_topic_found=${odom_topic_found}
tf_topic_found=${tf_topic_found}
tf_static_topic_found=${tf_static_topic_found}
cmd_vel_topic_found=${cmd_vel_topic_found}
imu_topic_found=${imu_topic_found}
map_topic_found=${map_topic_found}
scan_type=${scan_type}
odom_type=${odom_type}
cmd_vel_topic_checked=${cmd_vel_topic}
cmd_vel_type=${cmd_vel_type}
scan_type_ok=${scan_type_ok}
odom_type_ok=${odom_type_ok}
cmd_vel_type_ok=${cmd_vel_type_ok}
dry_run_result=${dry_run_result}

## Topic Rate Samples

| topic | hz_sample |
|---|---|
| /scan | $(topic_hz /scan) |
| /odom | $(topic_hz /odom) |

## Topic Info

| topic | info |
|---|---|
| /scan | $(topic_info /scan) |
| /odom | $(topic_info /odom) |
| /tf | $(topic_info /tf) |
| /tf_static | $(topic_info /tf_static) |
| ${cmd_vel_topic} | $(topic_info "${cmd_vel_topic}") |
| /imu | $(topic_info /imu) |
| /map | $(topic_info /map) |

## ROS Graph Snapshot

### Nodes

\`\`\`
${NODES}
\`\`\`

### Topics

\`\`\`
${TOPICS}
\`\`\`

### Services

\`\`\`
${SERVICES}
\`\`\`

### Actions

\`\`\`
${ACTIONS}
\`\`\`
EOF

echo "report=${OUT}"
echo "dry_run_result=${dry_run_result}"
exit 0
