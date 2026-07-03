#!/usr/bin/env bash
set -u
set -o pipefail
ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
RUN_DIR="${GROUND_EXPLORE_RUN_DIR:-${ROOT}/test-log/latest}"
if [ -L "${RUN_DIR}" ]; then RUN_DIR="$(readlink -f "${RUN_DIR}")"; fi
mkdir -p "${RUN_DIR}"
SUMMARY="${RUN_DIR}/preflight_required_scripts_v8_10.md"
ENV_OUT="${RUN_DIR}/preflight_required_scripts_v8_10.env"
critical=(
  scripts/audit_v8_9_explore_execution_v8_10.sh
  scripts/monitor_explore_execution_v8_10.py
  scripts/fallback_frontier_nav2_driver_v8_10.py
  scripts/return_home_nav2_v8_10.py
  scripts/generate_explore_lite_runtime_v8_10.py
  scripts/clear_nav2_costmaps_v8_10.sh
  scripts/check_nav2_execution_health_v8_10.py
  scripts/export_explore_watchdog_return_home_v8_10_package.sh
  scripts/emergency_stop_ground_v8_10.sh
  scripts/generate_nav2_runtime_params_v8_10.py
  scripts/validate_nav2_params_v8_10.py
  scripts/start_rviz_resilient_v8_10.sh
  scripts/start_nav2_background_v8_10.sh
  scripts/check_nav2_lifecycle_v8_10.py
  scripts/check_tf_sanity_v8_10.py
  scripts/send_short_nav2_goal_v8_10.py
  scripts/source_safe_env_setup_v8_5.sh
  scripts/self_safe_preclean_ground_v8_5.sh
  scripts/search_domain_consistent_stable_lock_pose_v8_6.sh
  scripts/evaluate_tb3_domain_consistent_pose_v8_6.py
)
missing=()
not_exec=()
py_fail=()
for rel in "${critical[@]}"; do
  path="${ROOT}/${rel}"
  [ -r "${path}" ] || { missing+=("${rel}"); continue; }
  case "${rel}" in *.sh) [ -x "${path}" ] || not_exec+=("${rel}") ;; esac
done
for rel in scripts/monitor_explore_execution_v8_10.py scripts/fallback_frontier_nav2_driver_v8_10.py scripts/return_home_nav2_v8_10.py scripts/generate_explore_lite_runtime_v8_10.py scripts/check_nav2_execution_health_v8_10.py scripts/generate_nav2_runtime_params_v8_10.py scripts/validate_nav2_params_v8_10.py scripts/check_nav2_lifecycle_v8_10.py scripts/check_tf_sanity_v8_10.py scripts/send_short_nav2_goal_v8_10.py; do
  [ -r "${ROOT}/${rel}" ] || continue
  python3 -m py_compile "${ROOT}/${rel}" >/dev/null 2>&1 || py_fail+=("${rel}")
done
status=PASS
[ "${#missing[@]}" -gt 0 ] && status=FAIL
[ "${#py_fail[@]}" -gt 0 ] && status=FAIL
[ "${status}" = PASS ] && [ "${#not_exec[@]}" -gt 0 ] && status=PARTIAL
cat >"${ENV_OUT}" <<EOF
preflight_required_scripts=${status}
missing_critical_scripts=${missing[*]:-NONE}
not_executable_scripts=${not_exec[*]:-NONE}
py_compile_failures=${py_fail[*]:-NONE}
EOF
cat >"${SUMMARY}" <<EOF
# Preflight Required Scripts V8.10

preflight_required_scripts=${status}
missing_critical_scripts=${missing[*]:-NONE}
not_executable_scripts=${not_exec[*]:-NONE}
py_compile_failures=${py_fail[*]:-NONE}
EOF
cat "${SUMMARY}"
[ "${status}" = FAIL ] && exit 10 || exit 0
