#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
RUN_DIR="${GROUND_EXPLORE_RUN_DIR:-${ROOT}/test-log/latest}"
if [ -L "${RUN_DIR}" ]; then RUN_DIR="$(readlink -f "${RUN_DIR}")"; fi
mkdir -p "${RUN_DIR}"
SUMMARY="${RUN_DIR}/preflight_required_scripts_v8_9.md"
ENV_OUT="${RUN_DIR}/preflight_required_scripts_v8_9.env"
critical=(
  scripts/audit_v8_8_nav2_params_and_rviz_crash_v8_9.sh
  scripts/source_safe_env_setup_v8_5.sh
  scripts/self_safe_preclean_ground_v8_5.sh
  scripts/search_domain_consistent_stable_lock_pose_v8_6.sh
  scripts/evaluate_tb3_domain_consistent_pose_v8_6.py
  scripts/check_tf_sanity_v8_9.py
  scripts/generate_nav2_runtime_params_v8_9.py
  scripts/validate_nav2_params_v8_9.py
  scripts/start_rviz_resilient_v8_9.sh
  scripts/start_nav2_background_v8_9.sh
  scripts/check_nav2_lifecycle_v8_9.py
  scripts/diagnose_nav2_bringup_v8_9.sh
  scripts/send_short_nav2_goal_v8_9.py
  scripts/run_explore_lite_nav2_v8_9.sh
  scripts/export_nav2_params_fix_rviz_recover_manual_explore_v8_9_package.sh
  scripts/emergency_stop_ground_v8_9.sh
)
noncritical=(scripts/check_process_visible_start_v8_7.sh)
missing_critical=()
missing_noncritical=()
not_exec=()
py_fail=()
for rel in "${critical[@]}"; do
  path="${ROOT}/${rel}"
  if [ ! -r "${path}" ]; then missing_critical+=("${rel}"); continue; fi
  case "${rel}" in *.sh) [ -x "${path}" ] || not_exec+=("${rel}") ;; esac
done
for rel in "${noncritical[@]}"; do
  path="${ROOT}/${rel}"
  if [ ! -r "${path}" ]; then missing_noncritical+=("${rel}"); continue; fi
  [ -x "${path}" ] || not_exec+=("${rel}")
done
for rel in scripts/evaluate_tb3_domain_consistent_pose_v8_6.py scripts/check_tf_sanity_v8_9.py scripts/generate_nav2_runtime_params_v8_9.py scripts/validate_nav2_params_v8_9.py scripts/check_nav2_lifecycle_v8_9.py scripts/send_short_nav2_goal_v8_9.py; do
  [ -r "${ROOT}/${rel}" ] || continue
  python3 -m py_compile "${ROOT}/${rel}" >/dev/null 2>&1 || py_fail+=("${rel}")
done
status=PASS
[ "${#missing_critical[@]}" -gt 0 ] && status=FAIL
[ "${#py_fail[@]}" -gt 0 ] && status=FAIL
if [ "${status}" = "PASS" ] && { [ "${#missing_noncritical[@]}" -gt 0 ] || [ "${#not_exec[@]}" -gt 0 ]; }; then status=PARTIAL; fi
cat >"${ENV_OUT}" <<EOF
preflight_required_scripts=${status}
missing_critical_count=${#missing_critical[@]}
missing_noncritical_count=${#missing_noncritical[@]}
fallback_process_check_available=YES
missing_critical_scripts=${missing_critical[*]:-NONE}
missing_noncritical_helpers=${missing_noncritical[*]:-NONE}
not_executable_scripts=${not_exec[*]:-NONE}
py_compile_failures=${py_fail[*]:-NONE}
EOF
cat >"${SUMMARY}" <<EOF
# Preflight Required Scripts V8.9

generated_at=$(date -Is)
root=${ROOT}
run_dir=${RUN_DIR}
preflight_required_scripts=${status}
missing_critical_count=${#missing_critical[@]}
missing_noncritical_count=${#missing_noncritical[@]}
fallback_process_check_available=YES
missing_critical_scripts=${missing_critical[*]:-NONE}
missing_noncritical_helpers=${missing_noncritical[*]:-NONE}
not_executable_scripts=${not_exec[*]:-NONE}
py_compile_failures=${py_fail[*]:-NONE}
EOF
cat "${SUMMARY}"
[ "${status}" = "FAIL" ] && exit 10 || exit 0
