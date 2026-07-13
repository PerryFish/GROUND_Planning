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
CONFIG="${RUN_DIR}/ground_explore_v8_11_lightweight.rviz"
LOG="${RUN_DIR}/logs/rviz_v8_11_lightweight.log"
SUMMARY="${RUN_DIR}/rviz_lightweight_v8_11.md"
ENV_OUT="${RUN_DIR}/rviz_process_v8_11.env"
cat >"${CONFIG}" <<'EOF'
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
  Global Options:
    Fixed Frame: map
EOF
rviz2 -d "${CONFIG}" >"${LOG}" 2>&1 &
pid="$!"
sleep 5 || true
started=NO
if kill -0 "${pid}" >/dev/null 2>&1; then started=YES; else pid=NONE; fi
cat >"${ENV_OUT}" <<EOF
rviz_mode=LIGHTWEIGHT_ONLY
rviz_resilient_mode=LIGHTWEIGHT_ONLY
rviz_full_attempted=NO
rviz_full_crashed=NO
rviz_started=${started}
rviz_lightweight_started=${started}
rviz_pid=${pid}
rviz_config_used=${CONFIG}
rviz_nonfatal=YES
EOF
cat >"${SUMMARY}" <<EOF
# RViz Lightweight Only V8.11

rviz_mode=LIGHTWEIGHT_ONLY
rviz_resilient_mode=LIGHTWEIGHT_ONLY
rviz_full_attempted=NO
rviz_full_crashed=NO
rviz_started=${started}
rviz_lightweight_started=${started}
rviz_pid=${pid}
rviz_config_used=${CONFIG}
rviz_nonfatal=YES
EOF
cat "${SUMMARY}"
exit 0
