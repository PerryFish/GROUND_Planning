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
mkdir -p "${RUN_DIR}/logs"
FULL_CONFIG="${ROOT}/rviz/ground_explore_v4_visual.rviz"
[ -r "${FULL_CONFIG}" ] || FULL_CONFIG="/opt/ros/humble/share/nav2_bringup/rviz/nav2_default_view.rviz"
LIGHT_CONFIG="${RUN_DIR}/ground_explore_v8_10_lightweight.rviz"
SUMMARY="${RUN_DIR}/rviz_resilient_v8_10.md"
ENV_OUT="${RUN_DIR}/rviz_process_v8_10.env"
FULL_LOG="${RUN_DIR}/logs/rviz_v8_10_full.log"
LIGHT_LOG="${RUN_DIR}/logs/rviz_v8_10_lightweight.log"

cat >"${LIGHT_CONFIG}" <<'EOF'
Panels:
  - Class: rviz_common/Displays
Visualization Manager:
  Class: ""
  Displays:
    - Class: rviz_default_plugins/Grid
      Enabled: true
      Name: Grid
    - Class: rviz_default_plugins/TF
      Enabled: true
      Name: TF
    - Class: rviz_default_plugins/Map
      Enabled: true
      Name: Map
      Topic:
        Value: /map
    - Class: rviz_default_plugins/LaserScan
      Enabled: true
      Name: LaserScan
      Topic:
        Value: /scan
    - Class: rviz_default_plugins/Odometry
      Enabled: true
      Name: Odometry
      Topic:
        Value: /odom
    - Class: rviz_default_plugins/Path
      Enabled: true
      Name: Plan
      Topic:
        Value: /plan
  Enabled: true
  Global Options:
    Fixed Frame: map
  Name: root
EOF

rviz_full_started=NO
rviz_full_crashed=NO
rviz_segfault_seen=NO
rviz_lightweight_started=NO
rviz_pid=NONE
rviz_config_used="${FULL_CONFIG}"

rviz2 -d "${FULL_CONFIG}" >"${FULL_LOG}" 2>&1 &
full_pid="$!"
rviz_full_started=YES
sleep 5 || true
if kill -0 "${full_pid}" >/dev/null 2>&1; then
  rviz_pid="${full_pid}"
else
  rviz_full_crashed=YES
  if grep -Eiq 'Segmentation fault|core dumped|段错误|核心已转储|segfault' "${FULL_LOG}" 2>/dev/null; then
    rviz_segfault_seen=YES
  fi
  rviz2 -d "${LIGHT_CONFIG}" >"${LIGHT_LOG}" 2>&1 &
  light_pid="$!"
  sleep 5 || true
  if kill -0 "${light_pid}" >/dev/null 2>&1; then
    rviz_lightweight_started=YES
    rviz_pid="${light_pid}"
    rviz_config_used="${LIGHT_CONFIG}"
  else
    rviz_pid=NONE
    rviz_config_used="${LIGHT_CONFIG}"
  fi
fi

cat >"${ENV_OUT}" <<EOF
rviz_full_started=${rviz_full_started}
rviz_full_crashed=${rviz_full_crashed}
rviz_segfault_seen=${rviz_segfault_seen}
rviz_lightweight_started=${rviz_lightweight_started}
rviz_pid=${rviz_pid}
rviz_config_used=${rviz_config_used}
rviz_nonfatal=YES
rviz_resilient_mode=$([ "${rviz_lightweight_started}" = YES ] && echo LIGHTWEIGHT || { [ "${rviz_pid}" != NONE ] && echo FULL || echo FAILED; })
EOF
cat >"${SUMMARY}" <<EOF
# RViz Resilient V8.10

rviz_full_started=${rviz_full_started}
rviz_full_crashed=${rviz_full_crashed}
rviz_segfault_seen=${rviz_segfault_seen}
rviz_lightweight_started=${rviz_lightweight_started}
rviz_pid=${rviz_pid}
rviz_config_used=${rviz_config_used}
rviz_nonfatal=YES
rviz_resilient_mode=$([ "${rviz_lightweight_started}" = YES ] && echo LIGHTWEIGHT || { [ "${rviz_pid}" != NONE ] && echo FULL || echo FAILED; })
EOF
cat "${SUMMARY}"
exit 0
