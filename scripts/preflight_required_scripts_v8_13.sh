#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
RUN_DIR="${GROUND_EXPLORE_RUN_DIR:-${ROOT}/test-log/latest}"
if [ -L "${RUN_DIR}" ]; then RUN_DIR="$(readlink -f "${RUN_DIR}")"; fi
mkdir -p "${RUN_DIR}"
ENV_OUT="${RUN_DIR}/preflight_required_scripts_v8_13.env"
REPORT="${RUN_DIR}/preflight_required_scripts_v8_13.md"

required=(
  host_run_quarantine_fix_v89_backbone_explore_return_home_v8_13.sh
  audit_v8_12_quarantine_false_fail_v8_13.sh
  select_clean_ros_domain_v8_13.sh
  check_ros_graph_quarantine_v8_13.sh
  start_gazebo_robust_gate_v8_13.sh
  start_rviz_lightweight_only_v8_13.sh
  check_nav2_lifecycle_observe_only_v8_13.py
  check_tf_sanity_v8_13.py
  send_short_nav2_goal_v8_13.py
  monitor_explore_execution_v8_13.py
  fallback_frontier_nav2_driver_v8_13.py
  return_home_nav2_v8_13.py
  run_explore_lite_nav2_v8_13.sh
  export_quarantine_fix_v89_backbone_explore_return_home_v8_13_package.sh
  emergency_stop_ground_v8_13.sh
  generate_nav2_runtime_params_v8_9.py
  validate_nav2_params_v8_9.py
  start_nav2_background_v8_9.sh
  check_nav2_lifecycle_v8_9.py
  search_domain_consistent_stable_lock_pose_v8_6.sh
  evaluate_tb3_domain_consistent_pose_v8_6.py
  source_safe_env_setup_v8_5.sh
  self_safe_preclean_ground_v8_5.sh
  generate_explore_lite_runtime_v8_10.py
  clear_nav2_costmaps_v8_10.sh
  check_nav2_execution_health_v8_10.py
)
missing=()
for f in "${required[@]}"; do
  [ -r "${ROOT}/scripts/${f}" ] || missing+=("${f}")
done
status=PASS
[ "${#missing[@]}" -gt 0 ] && status=FAIL
missing_join="$(IFS=,; echo "${missing[*]:-}")"
[ -n "${missing_join}" ] || missing_join=NONE
cat >"${ENV_OUT}" <<EOF
preflight_required_scripts=${status}
missing_critical_scripts=${missing_join}
missing_noncritical_helpers=NONE
EOF
cat >"${REPORT}" <<EOF
# Preflight Required Scripts V8.13

generated_at=$(date -Is)
preflight_required_scripts=${status}
missing_critical_scripts=${missing_join}
missing_noncritical_helpers=NONE
EOF
cat "${REPORT}"
[ "${status}" = PASS ]
