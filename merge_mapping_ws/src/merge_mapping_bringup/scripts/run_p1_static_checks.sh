#!/usr/bin/env bash
set -euo pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4_merge_Mapping"
WS="${ROOT}/merge_mapping_ws"
LOG_DIR="${ROOT}/merge_mapping_analysis/p1_bridge/logs"
mkdir -p "${LOG_DIR}"
LOG="${LOG_DIR}/run_p1_static_checks.log"
export ROS_LOG_DIR="${LOG_DIR}/ros_logs"
export COLCON_TRACE="${COLCON_TRACE:-}"
mkdir -p "${ROS_LOG_DIR}"

exec > >(tee "${LOG}") 2>&1

echo "P1 static checks started: $(date -Is)"
cd "${ROOT}"

echo "[1/7] package.xml check"
for pkg in bimodal_map_adapter ground_mapping_bridge ground_3d_projection localization_status_monitor merge_mapping_bringup; do
  test -f "${WS}/src/${pkg}/package.xml"
  test -f "${WS}/src/${pkg}/setup.py"
  test -f "${WS}/src/${pkg}/setup.cfg"
  grep -q "<name>${pkg}</name>" "${WS}/src/${pkg}/package.xml"
done

echo "[2/7] setup.py check"
python3 -m py_compile "${WS}"/src/*/setup.py

echo "[3/7] Python compile check"
python3 -m compileall -q "${WS}/src/bimodal_map_adapter" \
  "${WS}/src/ground_mapping_bridge" \
  "${WS}/src/ground_3d_projection" \
  "${WS}/src/localization_status_monitor" \
  "${WS}/src/merge_mapping_bringup"

echo "[4/7] launch --show-args check"
if [ -f "${WS}/install/setup.bash" ]; then
  set +u
  # shellcheck disable=SC1091
  source "${WS}/install/setup.bash"
  set -u
  ros2 launch merge_mapping_bringup ground_mapping_bridge_readonly.launch.py --show-args
  ros2 launch merge_mapping_bringup ground_mapping_explore_integrated_readonly.launch.py --show-args
else
  echo "WARN: install/setup.bash not found; launch --show-args skipped until build"
fi

echo "[5/7] core hash unchanged check"
sha256sum -c "${ROOT}/merge_mapping_analysis/p1_bridge/logs/core_hash_before.sha256"

echo "[6/7] cmd_vel safety grep"
if rg -n --glob '!**/run_p1_static_checks.sh' \
  "create_publisher\\([^\\n]*cmd_vel|Publisher\\([^\\n]*cmd_vel|/cmd_vel.*publish" "${WS}/src"; then
  echo "FAIL: found apparent cmd_vel publisher in P1 adapter workspace"
  exit 1
fi
echo "PASS: no cmd_vel publisher pattern found in P1 adapter workspace"

echo "[7/7] derived 2D map declaration check"
rg -n "DERIVED_2D_AUXILIARY_MAP|final delivery map is /bimodal/map_3d/pointcloud" "${WS}/src/ground_3d_projection"

echo "P1 static checks completed: $(date -Is)"
