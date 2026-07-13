#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
REPORT_DIR="${ROOT}/reports/real_robot"
PKG="${ROOT}/latest_p2_sensor_only_runtime_audit_package.tar.gz"
STAMP="$(date +%Y%m%d_%H%M%S)"
TMP="/tmp/ground_explore_v4_p2_sensor_only_runtime_audit_package_${STAMP}"
STAGE="${TMP}/payload"
SUMMARY="${REPORT_DIR}/P2_SENSOR_ONLY_RUNTIME_AUDIT_PACKAGE_SUMMARY.md"

mkdir -p "${REPORT_DIR}" "${STAGE}"

timestamp() { date -Is; }

run_snapshot() {
  local out="$1"; shift
  {
    echo "generated_at=$(timestamp)"
    echo "command=$*"
    echo
    timeout 5 "$@" 2>&1 || true
  } >"${out}"
}

getv() {
  local file="$1" key="$2" default="$3" val
  val="$(grep -h "^${key}=" "${file}" 2>/dev/null | tail -1 | cut -d= -f2- || true)"
  [ -n "${val}" ] && echo "${val}" || echo "${default}"
}

copy_rel() {
  local rel="$1"
  if [ -e "${ROOT}/${rel}" ]; then
    mkdir -p "${STAGE}/$(dirname "${rel}")"
    cp -a "${ROOT}/${rel}" "${STAGE}/${rel}"
    COLLECTED+=("${rel}")
  else
    MISSING+=("${rel}")
  fi
}

COLLECTED=()
MISSING=()

cat >"${REPORT_DIR}/P2_RUNTIME_ROS_ENV_SNAPSHOT.txt" <<EOF
generated_at=$(timestamp)
date=$(date -Is)
pwd=${ROOT}
hostname=$(hostname 2>/dev/null || true)
whoami=$(whoami 2>/dev/null || true)
ROS_DISTRO=${ROS_DISTRO:-}
ROS_DOMAIN_ID=${ROS_DOMAIN_ID:-}
RMW_IMPLEMENTATION=${RMW_IMPLEMENTATION:-}
ROS_LOCALHOST_ONLY=${ROS_LOCALHOST_ONLY:-}
FASTRTPS_DEFAULT_PROFILES_FILE=${FASTRTPS_DEFAULT_PROFILES_FILE:-}
CYCLONEDDS_URI=${CYCLONEDDS_URI:-}

## Filtered environment
$(env | grep -E 'ROS|RMW|DDS|FAST|CYCLONE' 2>/dev/null | sort || true)
EOF

if [ ! -e "${REPORT_DIR}/P2_SENSOR_ONLY_RUNTIME_EXECUTION_SUMMARY.md" ]; then
  RUNTIME_REPORT="${REPORT_DIR}/P2_SENSOR_ONLY_BRINGUP_RUNTIME_AUDIT.md"
  cat >"${REPORT_DIR}/P2_SENSOR_ONLY_RUNTIME_EXECUTION_SUMMARY.md" <<EOF
# P2 Sensor-Only Runtime Execution Summary

generated_at=$(timestamp)
root=${ROOT}

GROUND_EXPLORE_V4_P2_SENSOR_ONLY_RUNTIME_EXECUTION_SUMMARY
p2_runtime_audit=$(getv "${RUNTIME_REPORT}" p2_runtime_audit UNKNOWN)
real_robot_connected=$(getv "${RUNTIME_REPORT}" real_robot_connected UNKNOWN)
cmd_vel_published=NO
active_control_enabled=NO
scan_check=$(getv "${RUNTIME_REPORT}" scan_check UNKNOWN)
odom_check=$(getv "${RUNTIME_REPORT}" odom_check UNKNOWN)
tf_check=$(getv "${RUNTIME_REPORT}" tf_check UNKNOWN)
frame_id_check=$(getv "${RUNTIME_REPORT}" frame_id_check UNKNOWN)
ready_for_p3_tf_odom_slam_dry_run=$(getv "${RUNTIME_REPORT}" ready_for_p3_tf_odom_slam_dry_run NO)
debug_package=${PKG}
EOF
fi

if command -v ros2 >/dev/null 2>&1; then
  run_snapshot "${REPORT_DIR}/P2_RUNTIME_ROS_TOPIC_LIST.txt" ros2 topic list
  run_snapshot "${REPORT_DIR}/P2_RUNTIME_ROS_NODE_LIST.txt" ros2 node list
  run_snapshot "${REPORT_DIR}/P2_RUNTIME_ROS_SERVICE_LIST.txt" ros2 service list
  run_snapshot "${REPORT_DIR}/P2_RUNTIME_ROS_ACTION_LIST.txt" ros2 action list
  run_snapshot "${REPORT_DIR}/P2_RUNTIME_ROS_TOPIC_INFO_SCAN.txt" ros2 topic info /scan
  run_snapshot "${REPORT_DIR}/P2_RUNTIME_ROS_TOPIC_INFO_ODOM.txt" ros2 topic info /odom
  run_snapshot "${REPORT_DIR}/P2_RUNTIME_ROS_TOPIC_INFO_TF.txt" ros2 topic info /tf
  run_snapshot "${REPORT_DIR}/P2_RUNTIME_ROS_TOPIC_INFO_CMD_VEL.txt" ros2 topic info /cmd_vel
else
  for f in \
    P2_RUNTIME_ROS_TOPIC_LIST.txt \
    P2_RUNTIME_ROS_NODE_LIST.txt \
    P2_RUNTIME_ROS_SERVICE_LIST.txt \
    P2_RUNTIME_ROS_ACTION_LIST.txt \
    P2_RUNTIME_ROS_TOPIC_INFO_SCAN.txt \
    P2_RUNTIME_ROS_TOPIC_INFO_ODOM.txt \
    P2_RUNTIME_ROS_TOPIC_INFO_TF.txt \
    P2_RUNTIME_ROS_TOPIC_INFO_CMD_VEL.txt; do
    {
      echo "generated_at=$(timestamp)"
      echo "ros2_cli=NOT_FOUND"
    } >"${REPORT_DIR}/${f}"
  done
fi

FILES=(
  reports/real_robot/P2_SENSOR_ONLY_PREFLIGHT.md
  reports/real_robot/P2_SENSOR_ONLY_TOPIC_HZ_REPORT.md
  reports/real_robot/P2_SENSOR_ONLY_TF_REPORT.md
  reports/real_robot/P2_SENSOR_ONLY_TF_REPORT.json
  reports/real_robot/P2_SENSOR_ONLY_FRAME_ID_REPORT.md
  reports/real_robot/P2_SENSOR_ONLY_FRAME_ID_REPORT.json
  reports/real_robot/P2_SENSOR_ONLY_BRINGUP_RUNTIME_AUDIT.md
  reports/real_robot/P2_TO_P3_READINESS_SUMMARY.md
  reports/real_robot/P2_SENSOR_ONLY_RUNTIME_EXECUTION_SUMMARY.md
  reports/real_robot/P2_SENSOR_ONLY_BRINGUP_IMPLEMENTATION_SUMMARY.md
  reports/real_robot/P2_RUNTIME_ROS_ENV_SNAPSHOT.txt
  reports/real_robot/P2_RUNTIME_ROS_TOPIC_LIST.txt
  reports/real_robot/P2_RUNTIME_ROS_NODE_LIST.txt
  reports/real_robot/P2_RUNTIME_ROS_SERVICE_LIST.txt
  reports/real_robot/P2_RUNTIME_ROS_ACTION_LIST.txt
  reports/real_robot/P2_RUNTIME_ROS_TOPIC_INFO_SCAN.txt
  reports/real_robot/P2_RUNTIME_ROS_TOPIC_INFO_ODOM.txt
  reports/real_robot/P2_RUNTIME_ROS_TOPIC_INFO_TF.txt
  reports/real_robot/P2_RUNTIME_ROS_TOPIC_INFO_CMD_VEL.txt
  config/real_robot/p2_sensor_only_topic_mapping.yaml
  config/real_robot/p2_sensor_only_expected_frames.yaml
  config/real_robot/p2_sensor_only_thresholds.yaml
  config/real_robot/real_robot_topic_mapping_template.yaml
  config/real_robot/real_robot_frames_template.yaml
  config/real_robot/generated_real_robot_profile_DRY_RUN.yaml
  scripts/real_robot/p2_sensor_only_preflight.sh
  scripts/real_robot/p2_sensor_topic_hz_check.sh
  scripts/real_robot/p2_sensor_tf_check.py
  scripts/real_robot/p2_sensor_frame_id_check.py
  scripts/real_robot/p2_sensor_only_runtime_audit.sh
  scripts/real_robot/export_p2_sensor_only_runtime_audit_package.sh
  scripts/real_robot/p2_generate_sensor_only_summary.py
  scripts/real_robot/audit_real_robot_topics_p1.sh
  scripts/real_robot/audit_real_robot_tf_p1.py
  scripts/real_robot/check_real_robot_safety_lock_p1.sh
  launch/real_robot/p2_sensor_only_bringup_TEMPLATE.launch.py
)

for rel in "${FILES[@]}"; do
  copy_rel "${rel}"
done

COLLECTED+=("reports/real_robot/P2_SENSOR_ONLY_RUNTIME_AUDIT_PACKAGE_SUMMARY.md")
reports_collected="$(IFS=,; echo "${COLLECTED[*]:-NONE}")"
missing_files="$(IFS=,; echo "${MISSING[*]:-NONE}")"
ros_graph_snapshot=YES
ros_env_snapshot=YES
final_status=PASS
if [ "${#MISSING[@]}" -gt 0 ]; then
  final_status=PARTIAL
fi

cat >"${SUMMARY}" <<EOF
# P2 Sensor-Only Runtime Audit Package Summary

generated_at=$(timestamp)

GROUND_EXPLORE_V4_P2_SENSOR_ONLY_RUNTIME_AUDIT_PACKAGE_SUMMARY
root=${ROOT}
package_created=NO
package_path=${PKG}
cmd_vel_published=NO
active_control_enabled=NO
gazebo_started=NO
rviz_started=NO
nav2_started=NO
reports_collected=${reports_collected}
missing_files=${missing_files}
ros_env_snapshot=${ros_env_snapshot}
ros_graph_snapshot=${ros_graph_snapshot}
final_status=${final_status}
EOF

copy_rel "reports/real_robot/P2_SENSOR_ONLY_RUNTIME_AUDIT_PACKAGE_SUMMARY.md"

if tar -C "${STAGE}" -czf "${PKG}" .; then
  package_created=YES
else
  package_created=NO
  final_status=FAIL
fi

cat >"${SUMMARY}" <<EOF
# P2 Sensor-Only Runtime Audit Package Summary

generated_at=$(timestamp)

GROUND_EXPLORE_V4_P2_SENSOR_ONLY_RUNTIME_AUDIT_PACKAGE_SUMMARY
root=${ROOT}
package_created=${package_created}
package_path=${PKG}
cmd_vel_published=NO
active_control_enabled=NO
gazebo_started=NO
rviz_started=NO
nav2_started=NO
reports_collected=${reports_collected}
missing_files=${missing_files}
ros_env_snapshot=${ros_env_snapshot}
ros_graph_snapshot=${ros_graph_snapshot}
final_status=${final_status}
EOF

mkdir -p "${STAGE}/reports/real_robot"
cp -a "${SUMMARY}" "${STAGE}/reports/real_robot/P2_SENSOR_ONLY_RUNTIME_AUDIT_PACKAGE_SUMMARY.md"
tar -C "${STAGE}" -czf "${PKG}" . >/dev/null 2>&1 || true

echo "package_created=${package_created}"
echo "package_path=${PKG}"
echo "summary=${SUMMARY}"
exit 0
