#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
REPORT="${ROOT}/reports/REAL_ROBOT_READINESS_DRY_RUN_AUDIT_V1.md"
mkdir -p "${ROOT}/reports"

timestamp() { date -Is; }

has_cmd() { command -v "$1" >/dev/null 2>&1; }

run_ros() {
  timeout "${1}" "${@:2}" 2>&1 || true
}

topic_list() {
  run_ros 6 ros2 topic list
}

node_list() {
  run_ros 6 ros2 node list
}

topic_exists() {
  local topic="$1"
  printf '%s\n' "${TOPICS}" | grep -Fxq "${topic}"
}

node_exists() {
  local node="$1"
  printf '%s\n' "${NODES}" | grep -Fxq "${node}"
}

topic_status() {
  local topic="$1"
  if topic_exists "${topic}"; then
    echo "PRESENT"
  else
    echo "NOT_FOUND"
  fi
}

topic_info_summary() {
  local topic="$1"
  if topic_exists "${topic}"; then
    run_ros 6 ros2 topic info "${topic}" | tr '\n' ';' | sed 's/[[:space:]][[:space:]]*/ /g'
  else
    echo "NOT_FOUND"
  fi
}

topic_hz_summary() {
  local topic="$1"
  if topic_exists "${topic}"; then
    run_ros 10 ros2 topic hz "${topic}" | sed -n '1,8p' | tr '\n' ';' | sed 's/[[:space:]][[:space:]]*/ /g'
  else
    echo "NOT_FOUND"
  fi
}

tf_check() {
  local parent="$1"
  local child="$2"
  if ! has_cmd ros2; then
    echo "ROS2_CLI_NOT_FOUND"
    return 0
  fi
  if timeout 5 ros2 run tf2_ros tf2_echo "${parent}" "${child}" >/tmp/ground_explore_tf_check_v1.txt 2>&1; then
    echo "PRESENT"
  else
    local msg
    msg="$(sed -n '1,3p' /tmp/ground_explore_tf_check_v1.txt 2>/dev/null | tr '\n' ';' | sed 's/[[:space:]][[:space:]]*/ /g')"
    [ -n "${msg}" ] && echo "NOT_FOUND:${msg}" || echo "NOT_FOUND"
  fi
}

ROS_CLI=FOUND
if ! has_cmd ros2; then
  ROS_CLI=NOT_FOUND
  TOPICS=""
  NODES=""
else
  TOPICS="$(topic_list)"
  NODES="$(node_list)"
fi

GRAPH_STATUS=RUNNING
if [ "${ROS_CLI}" != "FOUND" ]; then
  GRAPH_STATUS=ROS2_CLI_NOT_FOUND
elif [ -z "$(printf '%s\n' "${TOPICS}" | awk 'NF{print; exit}')" ] && [ -z "$(printf '%s\n' "${NODES}" | awk 'NF{print; exit}')" ]; then
  GRAPH_STATUS=NOT_RUNNING
fi

map_or_slam=NOT_FOUND
if topic_exists "/map"; then
  map_or_slam="/map_PRESENT"
elif node_exists "/slam_toolbox"; then
  map_or_slam="/slam_toolbox_NODE_PRESENT"
fi

scan_hz="$(topic_hz_summary /scan)"
odom_hz="$(topic_hz_summary /odom)"

tf_map_odom="SKIP"
tf_odom_base_link="SKIP"
tf_odom_base_footprint="SKIP"
tf_base_link_laser="SKIP"
tf_base_footprint_laser="SKIP"
if [ "${GRAPH_STATUS}" = "RUNNING" ]; then
  tf_map_odom="$(tf_check map odom)"
  tf_odom_base_link="$(tf_check odom base_link)"
  tf_odom_base_footprint="$(tf_check odom base_footprint)"
  tf_base_link_laser="$(tf_check base_link laser)"
  tf_base_footprint_laser="$(tf_check base_footprint laser)"
fi

overall=PASS
if [ "${GRAPH_STATUS}" != "RUNNING" ]; then
  overall=NOT_RUNNING
elif ! topic_exists "/scan" || ! topic_exists "/odom" || ! topic_exists "/tf" || ! topic_exists "/tf_static" || ! topic_exists "/cmd_vel"; then
  overall=FAIL
elif [ "${map_or_slam}" = "NOT_FOUND" ]; then
  overall=FAIL
fi

cat >"${REPORT}" <<EOF
# Real Robot Readiness Dry Run Audit V1

generated_at=$(timestamp)
root=${ROOT}

GROUND_EXPLORE_V4_REAL_ROBOT_READINESS_DRY_RUN_AUDIT_V1
ros2_cli=${ROS_CLI}
graph_status=${GRAPH_STATUS}
overall=${overall}
real_cmd_vel_published=NO
gazebo_started=NO
rviz_started=NO
nav2_started=NO
slam_started=NO

## Topic Presence

| topic_or_node | status | info |
|---|---|---|
| /scan | $(topic_status /scan) | $(topic_info_summary /scan) |
| /odom | $(topic_status /odom) | $(topic_info_summary /odom) |
| /tf | $(topic_status /tf) | $(topic_info_summary /tf) |
| /tf_static | $(topic_status /tf_static) | $(topic_info_summary /tf_static) |
| /cmd_vel | $(topic_status /cmd_vel) | $(topic_info_summary /cmd_vel) |
| /map_or_/slam_toolbox | ${map_or_slam} | /map topic or /slam_toolbox node is acceptable for dry run |
| /imu | $(topic_status /imu) | optional |

## Topic Rate Samples

| topic | hz_sample |
|---|---|
| /scan | ${scan_hz} |
| /odom | ${odom_hz} |

## TF Checks

| transform | status |
|---|---|
| map->odom | ${tf_map_odom} |
| odom->base_link | ${tf_odom_base_link} |
| odom->base_footprint | ${tf_odom_base_footprint} |
| base_link->laser | ${tf_base_link_laser} |
| base_footprint->laser | ${tf_base_footprint_laser} |

## Notes

- This script is observe-only.
- It does not start Gazebo, RViz, SLAM, Nav2, or explore_lite.
- It does not publish /cmd_vel.
- If graph_status is NOT_RUNNING, bring up the real robot drivers in sensor-only mode and rerun this script.
EOF

echo "report=${REPORT}"
echo "overall=${overall}"
exit 0
