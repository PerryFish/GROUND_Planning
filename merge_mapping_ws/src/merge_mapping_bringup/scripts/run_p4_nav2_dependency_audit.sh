#!/usr/bin/env bash
set -euo pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4_merge_Mapping"
LOG_DIR="${ROOT}/merge_mapping_analysis/p4_nav2_shadow/logs"
LOG="${LOG_DIR}/nav2_dependency_audit.log"
STATUS="${LOG_DIR}/nav2_dependency_status.env"
mkdir -p "${LOG_DIR}"

set +u
source /opt/ros/humble/setup.bash
set -u

exec > >(tee "${LOG}") 2>&1
echo "P4 Nav2 dependency audit: $(date -Is)"
check_pkg() {
  local key="$1"
  local pkg="$2"
  if ros2 pkg prefix "${pkg}" >/dev/null 2>&1; then
    echo "${key}=YES" >> "${STATUS}"
    echo "${pkg}: YES"
  else
    echo "${key}=NO" >> "${STATUS}"
    echo "${pkg}: NO"
  fi
}
rm -f "${STATUS}"
check_pkg nav2_bringup_available nav2_bringup
check_pkg nav2_msgs_available nav2_msgs
check_pkg nav2_planner_available nav2_planner
check_pkg nav2_controller_available nav2_controller
check_pkg nav2_bt_navigator_available nav2_bt_navigator
check_pkg nav2_lifecycle_manager_available nav2_lifecycle_manager
echo "--- executables"
ros2 pkg executables nav2_planner || true
ros2 pkg executables nav2_controller || true
ros2 pkg executables nav2_bt_navigator || true
ros2 pkg executables nav2_lifecycle_manager || true
echo "--- interfaces"
ros2 interface show nav2_msgs/action/ComputePathToPose || true
ros2 interface show nav2_msgs/action/NavigateToPose || true
echo "--- nav2 files"
find "${ROOT}/Ground_Explore_v4_merge_prepare" "${ROOT}/merge_mapping_ws" -type f \( -name "*nav2*.yaml" -o -name "*nav2*.launch.py" -o -name "*navigation*.launch.py" -o -name "*.xml" \) 2>/dev/null | sort > "${LOG_DIR}/nav2_file_candidates.txt"
sed -n '1,240p' "${LOG_DIR}/nav2_file_candidates.txt"
if grep -q '=NO' "${STATUS}"; then
  echo "p4a_dependency_audit=PARTIAL" >> "${STATUS}"
else
  echo "p4a_dependency_audit=PASS" >> "${STATUS}"
fi
cat "${STATUS}"
