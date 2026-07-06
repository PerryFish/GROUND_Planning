#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
RUN_DIR="${GROUND_EXPLORE_RUN_DIR:-${ROOT}/test-log/latest}"
CONFIG=""
OUTPUT_ENV=""
while [ "$#" -gt 0 ]; do
  case "$1" in
    --run-dir) RUN_DIR="$2"; shift 2 ;;
    --config) CONFIG="$2"; shift 2 ;;
    --output-env) OUTPUT_ENV="$2"; shift 2 ;;
    *) shift ;;
  esac
done
if [ -L "${RUN_DIR}" ]; then RUN_DIR="$(readlink -f "${RUN_DIR}")"; fi
mkdir -p "${RUN_DIR}/logs"
[ -n "${CONFIG}" ] || CONFIG="${RUN_DIR}/ground_explore_v8_14_interactive.rviz"
[ -n "${OUTPUT_ENV}" ] || OUTPUT_ENV="${RUN_DIR}/rviz_process_v8_14.env"
SUMMARY="${RUN_DIR}/rviz_persistent_v8_14.md"
LOG="${RUN_DIR}/logs/rviz_v8_14.log"
ULTRA="${RUN_DIR}/ground_explore_v8_14_ultra_light.rviz"

start_rviz() {
  local config="$1" log="$2"
  rviz2 -d "${config}" >"${log}" 2>&1 &
  echo "$!"
}

rviz_config_used="${CONFIG}"
rviz_mode=INTERACTIVE_LIGHTWEIGHT
rviz_interactive_view=YES
rviz_restart_count=0
rviz_started=NO
rviz_pid=NONE

if [ ! -r "${CONFIG}" ]; then
  python3 "${ROOT}/scripts/generate_interactive_rviz_config_v8_14.py" --run-dir "${RUN_DIR}" --output "${CONFIG}" >/dev/null 2>&1 || true
fi

pid="$(start_rviz "${CONFIG}" "${LOG}")"
sleep 5 || true
if kill -0 "${pid}" >/dev/null 2>&1; then
  rviz_started=YES
  rviz_pid="${pid}"
else
  rviz_restart_count=1
  pid="$(start_rviz "${CONFIG}" "${RUN_DIR}/logs/rviz_v8_14_restart1.log")"
  sleep 5 || true
  if kill -0 "${pid}" >/dev/null 2>&1; then
    rviz_started=YES
    rviz_pid="${pid}"
  else
    cat >"${ULTRA}" <<'EOF'
Panels:
  - Class: rviz_common/Displays
Visualization Manager:
  Displays:
    - Class: rviz_default_plugins/Grid
      Enabled: true
      Name: Grid
    - Class: rviz_default_plugins/TF
      Enabled: true
      Name: TF
    - Class: rviz_default_plugins/LaserScan
      Enabled: true
      Name: LaserScan
      Topic:
        Value: /scan
  Global Options:
    Fixed Frame: odom
  Views:
    Current:
      Class: rviz_default_plugins/Orbit
      Distance: 8
      Pitch: 0.785
      Target Frame: base_link
      Yaw: 0.785
EOF
    rviz_config_used="${ULTRA}"
    rviz_mode=ULTRA_LIGHT
    rviz_interactive_view=YES
    rviz_restart_count=2
    pid="$(start_rviz "${ULTRA}" "${RUN_DIR}/logs/rviz_v8_14_ultra_light.log")"
    sleep 5 || true
    if kill -0 "${pid}" >/dev/null 2>&1; then
      rviz_started=YES
      rviz_pid="${pid}"
    fi
  fi
fi

cat >"${OUTPUT_ENV}" <<EOF
rviz_started=${rviz_started}
rviz_pid=${rviz_pid}
rviz_config_used=${rviz_config_used}
rviz_restart_count=${rviz_restart_count}
rviz_interactive_view=${rviz_interactive_view}
rviz_mode=${rviz_mode}
rviz_nonfatal=YES
EOF
cat >"${SUMMARY}" <<EOF
# RViz Interactive Persistent V8.14

rviz_started=${rviz_started}
rviz_pid=${rviz_pid}
rviz_config_used=${rviz_config_used}
rviz_restart_count=${rviz_restart_count}
rviz_interactive_view=${rviz_interactive_view}
rviz_mode=${rviz_mode}
rviz_nonfatal=YES
EOF
cat "${SUMMARY}"
exit 0
