#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
REPORT="${ROOT}/reports/real_robot/P2_SENSOR_ONLY_TOPIC_HZ_REPORT.md"
THRESH="${ROOT}/config/real_robot/p2_sensor_only_thresholds.yaml"
mkdir -p "${ROOT}/reports/real_robot"

timestamp() { date -Is; }
run_ros() { timeout "$1" "${@:2}" 2>&1 || true; }

get_threshold() {
  local section="$1" key="$2" default="$3" val
  val="$(awk -v section="${section}" -v key="${key}" '
    $0 ~ "^[[:space:]]*" section ":" {in_section=1; next}
    in_section && $0 ~ "^[^[:space:]]" {in_section=0}
    in_section && $1 == key ":" {print $2; exit}
  ' "${THRESH}" 2>/dev/null | sed 's/"//g')"
  [ -n "${val}" ] && echo "${val}" || echo "${default}"
}

parse_hz() {
  awk '/average rate:/ {print $3; found=1} END{if(!found) print "UNKNOWN"}'
}

topic_exists() {
  local topic="$1"
  printf '%s\n' "${TOPICS}" | grep -Fxq "${topic}"
}

topic_type() {
  local topic="$1"
  topic_exists "${topic}" && run_ros 5 ros2 topic type "${topic}" | sed -n '1p' || echo MISSING
}

topic_info_line() {
  local topic="$1"
  topic_exists "${topic}" && run_ros 5 ros2 topic info "${topic}" | tr '\n' ';' | sed 's/[[:space:]][[:space:]]*/ /g' || echo MISSING
}

hz_sample() {
  local topic="$1" timeout_sec="$2"
  topic_exists "${topic}" && run_ros "${timeout_sec}" ros2 topic hz "${topic}" || echo MISSING
}

hz_status() {
  local found="$1" type="$2" expected_type="$3" hz="$4" min_hz="$5"
  if [ "${found}" != "YES" ]; then echo MISSING; return 0; fi
  if [ "${type}" != "${expected_type}" ]; then echo FAIL; return 0; fi
  awk -v hz="${hz}" -v min="${min_hz}" 'BEGIN{if(hz+0 >= min+0) exit 0; exit 1}' && echo PASS || echo FAIL
}

ros2_available=YES
command -v ros2 >/dev/null 2>&1 || ros2_available=NO
if [ "${ros2_available}" = "YES" ]; then
  TOPICS="$(run_ros 6 ros2 topic list)"
  NODES="$(run_ros 6 ros2 node list)"
else
  TOPICS=""
  NODES=""
fi

graph_status=RUNNING
if [ "${ros2_available}" = "NO" ] || [ -z "$(printf '%s\n%s\n' "${TOPICS}" "${NODES}" | awk 'NF{print; exit}')" ]; then
  graph_status=NOT_RUNNING
fi

scan_min="$(get_threshold scan min_hz 5.0)"
odom_min="$(get_threshold odom min_hz 10.0)"
scan_timeout="$(get_threshold scan timeout_sec 5)"
odom_timeout="$(get_threshold odom timeout_sec 5)"

scan_found="$(topic_exists /scan && echo YES || echo NO)"
odom_found="$(topic_exists /odom && echo YES || echo NO)"
imu_found="$(topic_exists /imu && echo YES || echo OPTIONAL_MISSING)"

scan_type="$(topic_type /scan)"
odom_type="$(topic_type /odom)"
imu_type="$(topic_type /imu)"

scan_hz_raw="$(hz_sample /scan "${scan_timeout}")"
odom_hz_raw="$(hz_sample /odom "${odom_timeout}")"
imu_hz_raw="$(hz_sample /imu 5)"
scan_hz="$(printf '%s\n' "${scan_hz_raw}" | parse_hz)"
odom_hz="$(printf '%s\n' "${odom_hz_raw}" | parse_hz)"
imu_hz="$(printf '%s\n' "${imu_hz_raw}" | parse_hz)"

scan_hz_status="$(hz_status "${scan_found}" "${scan_type}" "sensor_msgs/msg/LaserScan" "${scan_hz}" "${scan_min}")"
odom_hz_status="$(hz_status "${odom_found}" "${odom_type}" "nav_msgs/msg/Odometry" "${odom_hz}" "${odom_min}")"
imu_hz_status=OPTIONAL_MISSING
[ "${imu_found}" = "YES" ] && imu_hz_status=PASS

topic_hz_check=FAIL
if [ "${graph_status}" = "NOT_RUNNING" ]; then
  topic_hz_check=NOT_RUNNING
elif [ "${scan_hz_status}" = "PASS" ] && [ "${odom_hz_status}" = "PASS" ]; then
  topic_hz_check=PASS
elif [ "${scan_found}" = "YES" ] || [ "${odom_found}" = "YES" ]; then
  topic_hz_check=PARTIAL
fi

cat >"${REPORT}" <<EOF
# P2 Sensor-Only Topic Hz Report

generated_at=$(timestamp)
root=${ROOT}

GROUND_EXPLORE_V4_P2_SENSOR_ONLY_TOPIC_HZ_REPORT
ros2_available=${ros2_available}
graph_status=${graph_status}
scan_found=${scan_found}
scan_type=${scan_type}
scan_hz=${scan_hz}
scan_hz_status=${scan_hz_status}
odom_found=${odom_found}
odom_type=${odom_type}
odom_hz=${odom_hz}
odom_hz_status=${odom_hz_status}
imu_found=${imu_found}
imu_type=${imu_type}
imu_hz=${imu_hz}
imu_hz_status=${imu_hz_status}
cmd_vel_published=NO
topic_hz_check=${topic_hz_check}

## Topic Info

| topic | info |
|---|---|
| /scan | $(topic_info_line /scan) |
| /odom | $(topic_info_line /odom) |
| /imu | $(topic_info_line /imu) |

## Hz Raw Samples

### /scan

\`\`\`
${scan_hz_raw}
\`\`\`

### /odom

\`\`\`
${odom_hz_raw}
\`\`\`

### /imu

\`\`\`
${imu_hz_raw}
\`\`\`
EOF

cat "${REPORT}"
exit 0
