#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
REPORT="${ROOT}/reports/real_robot/P2_SENSOR_ONLY_BRINGUP_RUNTIME_AUDIT.md"
EXECUTION_SUMMARY="${ROOT}/reports/real_robot/P2_SENSOR_ONLY_RUNTIME_EXECUTION_SUMMARY.md"
DEBUG_PACKAGE="${ROOT}/latest_p2_sensor_only_runtime_audit_package.tar.gz"
mkdir -p "${ROOT}/reports/real_robot"

timestamp() { date -Is; }
getv() {
  local file="$1" key="$2" default="$3" val
  val="$(grep -h "^${key}=" "${file}" 2>/dev/null | tail -1 | cut -d= -f2- || true)"
  [ -n "${val}" ] && echo "${val}" || echo "${default}"
}

status_to_check() {
  local status="$1"
  case "${status}" in
    PASS) echo PASS ;;
    PARTIAL) echo PARTIAL ;;
    NOT_RUNNING) echo MISSING ;;
    MISSING) echo MISSING ;;
    *) echo FAIL ;;
  esac
}

cd "${ROOT}" || exit 2

bash scripts/real_robot/p2_sensor_only_preflight.sh >/tmp/ground_explore_p2_preflight.log 2>&1 || true
bash scripts/real_robot/p2_sensor_topic_hz_check.sh >/tmp/ground_explore_p2_topic_hz.log 2>&1 || true
python3 scripts/real_robot/p2_sensor_tf_check.py >/tmp/ground_explore_p2_tf.log 2>&1 || true
python3 scripts/real_robot/p2_sensor_frame_id_check.py >/tmp/ground_explore_p2_frame_id.log 2>&1 || true

PREFLIGHT="${ROOT}/reports/real_robot/P2_SENSOR_ONLY_PREFLIGHT.md"
HZ="${ROOT}/reports/real_robot/P2_SENSOR_ONLY_TOPIC_HZ_REPORT.md"
TF="${ROOT}/reports/real_robot/P2_SENSOR_ONLY_TF_REPORT.md"
FRAME="${ROOT}/reports/real_robot/P2_SENSOR_ONLY_FRAME_ID_REPORT.md"

preflight="$(getv "${PREFLIGHT}" p2_preflight FAIL)"
topic_hz="$(getv "${HZ}" topic_hz_check FAIL)"
scan_status="$(getv "${HZ}" scan_hz_status MISSING)"
odom_status="$(getv "${HZ}" odom_hz_status MISSING)"
tf_status="$(getv "${TF}" tf_check FAIL)"
frame_status="$(getv "${FRAME}" frame_id_check FAIL)"

scan_check="$(status_to_check "${scan_status}")"
odom_check="$(status_to_check "${odom_status}")"
tf_check="$(status_to_check "${tf_status}")"
frame_id_check="$(status_to_check "${frame_status}")"

real_robot_connected=UNKNOWN
graph_status="$(getv "${HZ}" graph_status UNKNOWN)"
if [ "${graph_status}" = "NOT_RUNNING" ]; then
  real_robot_connected=NO
elif [ "${scan_check}" = "PASS" ] || [ "${odom_check}" = "PASS" ]; then
  real_robot_connected=YES
fi

ready_for_p3_tf_odom_slam_dry_run=NO
p2_runtime_audit=FAIL
if [ "${topic_hz}" = "NOT_RUNNING" ] || [ "${tf_status}" = "NOT_RUNNING" ] || [ "${frame_status}" = "NOT_RUNNING" ]; then
  p2_runtime_audit=NOT_RUNNING
elif [ "${preflight}" = "PASS" ] && [ "${scan_check}" = "PASS" ] && [ "${odom_check}" = "PASS" ] && [ "${tf_check}" = "PASS" ] && [ "${frame_id_check}" = "PASS" ]; then
  p2_runtime_audit=PASS
  ready_for_p3_tf_odom_slam_dry_run=YES
elif [ "${scan_check}" = "PASS" ] || [ "${odom_check}" = "PASS" ] || [ "${tf_check}" = "PASS" ] || [ "${frame_id_check}" = "PASS" ]; then
  p2_runtime_audit=PARTIAL
fi

cat >"${REPORT}" <<EOF
# P2 Sensor-Only Bringup Runtime Audit

generated_at=$(timestamp)
root=${ROOT}

GROUND_EXPLORE_V4_P2_SENSOR_ONLY_BRINGUP_RUNTIME_AUDIT
p2_runtime_audit=${p2_runtime_audit}
real_robot_connected=${real_robot_connected}
cmd_vel_published=NO
scan_check=${scan_check}
odom_check=${odom_check}
tf_check=${tf_check}
frame_id_check=${frame_id_check}
ready_for_p3_tf_odom_slam_dry_run=${ready_for_p3_tf_odom_slam_dry_run}
debug_package=${DEBUG_PACKAGE}

## Source Reports

- ${PREFLIGHT}
- ${HZ}
- ${TF}
- ${FRAME}
EOF

python3 scripts/real_robot/p2_generate_sensor_only_summary.py >/tmp/ground_explore_p2_summary.log 2>&1 || true

cat >"${EXECUTION_SUMMARY}" <<EOF
# P2 Sensor-Only Runtime Execution Summary

generated_at=$(timestamp)
root=${ROOT}

GROUND_EXPLORE_V4_P2_SENSOR_ONLY_RUNTIME_EXECUTION_SUMMARY
p2_runtime_audit=${p2_runtime_audit}
real_robot_connected=${real_robot_connected}
cmd_vel_published=NO
active_control_enabled=NO
scan_check=${scan_check}
odom_check=${odom_check}
tf_check=${tf_check}
frame_id_check=${frame_id_check}
ready_for_p3_tf_odom_slam_dry_run=${ready_for_p3_tf_odom_slam_dry_run}
debug_package=${DEBUG_PACKAGE}
EOF

bash scripts/real_robot/export_p2_sensor_only_runtime_audit_package.sh >/tmp/ground_explore_p2_package_export.log 2>&1 || true

cat "${REPORT}"
echo "debug_package=${DEBUG_PACKAGE}"
exit 0
