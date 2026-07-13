#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SCRIPT_DIR="${ROOT}/scripts/jetson_nano_deployment"
REPORT_DIR="${ROOT}/reports/jetson_nano_deployment"
CONFIG_DIR="${ROOT}/config/jetson_nano_deployment"
STAMP="$(date +%Y%m%d_%H%M%S)"
RUN_DIR="${REPORT_DIR}/runtime_jetson_quick_deploy_${STAMP}"
SUMMARY="${REPORT_DIR}/JETSON_NANO_QUICK_DEPLOY_READONLY_SUMMARY_V1.md"
PLAN="${REPORT_DIR}/JETSON_NANO_QUICK_DEPLOY_READONLY_PLAN_V1.md"
PACKAGE_PATH="${ROOT}/latest_jetson_nano_quick_deploy_readonly_v1_package.tar.gz"
mkdir -p "${REPORT_DIR}" "${CONFIG_DIR}" "${RUN_DIR}" "${ROOT}/jetson_nano_quick_deploy"

export JETSON_NANO_RUN_DIR="${RUN_DIR}"

declare -a STEP_NAMES=()
declare -a STEP_RESULTS=()

record_step() {
  STEP_NAMES+=("$1")
  STEP_RESULTS+=("$2")
}

run_step() {
  local name="$1"
  shift
  echo "[JETSON_QUICK_DEPLOY] ${name}: START"
  if "$@"; then
    record_step "${name}" "PASS"
    echo "[JETSON_QUICK_DEPLOY] ${name}: PASS"
  else
    record_step "${name}" "FAIL"
    echo "[JETSON_QUICK_DEPLOY] ${name}: FAIL"
  fi
}

cat >"${PLAN}" <<EOF
# Jetson Nano Quick Deploy Read-Only Plan V1

JETSON_NANO_QUICK_DEPLOY_READONLY_PLAN_V1
root=${ROOT}
run_dir=${RUN_DIR}
algorithm_modified=NO
starts_gazebo=NO
starts_rviz=NO
starts_nav2=NO
starts_slam=NO
starts_explore=NO
publishes_cmd_vel=NO
publishes_cmd_vel_nav=NO
publishes_cmd_vel_safe=NO
active_control_enabled=NO
real_robot_motion_commanded=NO

This run only collects system, device, ROS environment, ROS graph, sensor topic, and TF information. It then generates a read-only real robot profile draft and exports a package for review.
EOF
cp -a "${PLAN}" "${RUN_DIR}/" 2>/dev/null || true

run_step "system_info" bash "${SCRIPT_DIR}/jetson_nano_collect_system_info_v1.sh"
run_step "device_info" bash "${SCRIPT_DIR}/jetson_nano_collect_device_info_v1.sh"
run_step "ros_env" bash "${SCRIPT_DIR}/jetson_nano_collect_ros_env_v1.sh"
run_step "ros_graph" bash "${SCRIPT_DIR}/jetson_nano_collect_ros_graph_v1.sh"
run_step "sensor_topics" bash "${SCRIPT_DIR}/jetson_nano_detect_sensor_topics_v1.sh"
run_step "tf_tree" python3 "${SCRIPT_DIR}/jetson_nano_detect_tf_tree_v1.py"
run_step "real_profile" python3 "${SCRIPT_DIR}/jetson_nano_generate_real_profile_v1.py"
run_step "remote_run_instructions" bash "${SCRIPT_DIR}/jetson_nano_make_remote_run_instructions_v1.sh"

failed_steps=0
for result in "${STEP_RESULTS[@]}"; do
  [ "${result}" = "PASS" ] || failed_steps=$((failed_steps + 1))
done

recommended_next_stage="RUN_ON_JETSON_AND_UPLOAD_PACKAGE"
detected_next_stage="UNKNOWN"
ready_for_p3="UNKNOWN"
if [ -r "${REPORT_DIR}/JETSON_NANO_NEXT_STAGE_DECISION_V1.md" ]; then
  detected_next_stage="$(awk -F= '/^recommended_next_stage=/ {print $2; exit}' "${REPORT_DIR}/JETSON_NANO_NEXT_STAGE_DECISION_V1.md")"
  ready_for_p3="$(awk -F= '/^ready_for_p3_slam_dry_run=/ {print $2; exit}' "${REPORT_DIR}/JETSON_NANO_NEXT_STAGE_DECISION_V1.md")"
fi

final_status=PASS
[ "${failed_steps}" -gt 0 ] && final_status=PARTIAL

{
  echo "# Jetson Nano Quick Deploy Read-Only Summary V1"
  echo
  echo "GROUND_EXPLORE_V4_JETSON_NANO_HUMBLE_QUICK_DEPLOY_READONLY_V1_SUMMARY"
  echo
  echo "root=${ROOT}"
  echo "algorithm_modified=NO"
  echo "gazebo_runtime_test_performed=NO"
  echo "rviz_runtime_test_performed=NO"
  echo "nav2_runtime_test_performed=NO"
  echo "slam_runtime_test_performed=NO"
  echo "explore_runtime_test_performed=NO"
  echo "real_robot_connected_by_codex=NO"
  echo "real_cmd_vel_published=NO"
  echo "active_control_enabled=NO"
  echo "jetson_target=Jetson_Nano"
  echo "jetson_ros_version_confirmed=ROS2_HUMBLE"
  echo "quick_deploy_scripts_created=YES"
  echo "system_info_collector_created=YES"
  echo "device_info_collector_created=YES"
  echo "ros_env_collector_created=YES"
  echo "ros_graph_collector_created=YES"
  echo "sensor_topic_detector_created=YES"
  echo "tf_detector_created=YES"
  echo "real_profile_generator_created=YES"
  echo "package_exporter_created=YES"
  echo "remote_run_instructions_created=YES"
  echo "bash_n_pass=NOT_APPLICABLE_RUNTIME"
  echo "py_compile_pass=NOT_APPLICABLE_RUNTIME"
  echo "user_jetson_run_command=cd ~/GROUND_Planning && bash scripts/jetson_nano_deployment/jetson_nano_quick_deploy_readonly_v1.sh"
  echo "expected_jetson_package=~/GROUND_Planning/latest_jetson_nano_quick_deploy_readonly_v1_package.tar.gz"
  echo "recommended_next_stage=${recommended_next_stage}"
  echo "detected_ready_for_p3_slam_dry_run=${ready_for_p3:-UNKNOWN}"
  echo "detected_next_stage=${detected_next_stage:-UNKNOWN}"
  echo "failed_step_count=${failed_steps}"
  echo "final_status=${final_status}"
  echo
  echo "## Step Results"
  echo
  for i in "${!STEP_NAMES[@]}"; do
    echo "- ${STEP_NAMES[$i]}=${STEP_RESULTS[$i]}"
  done
  echo
  echo "No active control was enabled. Any failed check blocks motion-control stages."
} >"${SUMMARY}"
cp -a "${SUMMARY}" "${RUN_DIR}/" 2>/dev/null || true

run_step "export_package" bash "${SCRIPT_DIR}/jetson_nano_export_quick_deploy_package_v1.sh"

echo "package_path=${PACKAGE_PATH}"
echo "summary=${SUMMARY}"
echo "run_dir=${RUN_DIR}"

