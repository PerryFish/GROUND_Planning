#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
REPORT="${ROOT}/reports/V8_18_CTRLC_RVIZ_SHUTDOWN_FIX_AUDIT.md"
mkdir -p "${ROOT}/reports"

v8_17_pipeline_tee_detected=NO
if grep -Eq '>\s*>\(tee -a .*stable_entrypoint_console\.log' "${ROOT}/scripts/run_v8_17_forced_host_sim_validation.sh" 2>/dev/null || grep -Eq '\|\s*tee' "${ROOT}/scripts/run_v8_17_forced_host_sim_validation.sh" 2>/dev/null; then
  v8_17_pipeline_tee_detected=YES
fi

v8_17_ctrlc_cleanup_missing=YES
if grep -q 'host_run_v8_18_forced_host_sim_validation_shutdown_safe.sh' "${ROOT}/scripts/host_run_v8_17_forced_host_sim_validation.sh" 2>/dev/null; then
  v8_17_ctrlc_cleanup_missing=NO
elif grep -q 'stop_rviz_keepalive' "${ROOT}/scripts/run_v8_17_forced_host_sim_validation.sh" 2>/dev/null; then
  v8_17_ctrlc_cleanup_missing=NO
fi

v8_14_keepalive_monitor_detected=NO
[ -e "${ROOT}/scripts/monitor_rviz_keepalive_v8_14.sh" ] && v8_14_keepalive_monitor_detected=YES

v8_14_1_shutdown_safe_exists=NO
[ -e "${ROOT}/scripts/host_run_persistent_interactive_rviz_return_home_v8_14_1.sh" ] && v8_14_1_shutdown_safe_exists=YES

emergency_stop_cleans_keepalive=NO
if grep -q 'stop_rviz_keepalive_v8_18.sh' "${ROOT}/scripts/emergency_stop_ground_v8_18.sh" 2>/dev/null; then
  emergency_stop_cleans_keepalive=YES
elif grep -q 'monitor_rviz_keepalive' "${ROOT}/scripts/emergency_stop_ground_v8_14.sh" 2>/dev/null; then
  emergency_stop_cleans_keepalive=YES
fi

recommended_entrypoint=NO
if [ -x "${ROOT}/scripts/host_run_v8_18_forced_host_sim_validation_shutdown_safe.sh" ] && grep -q 'host_run_v8_18_forced_host_sim_validation_shutdown_safe.sh' "${ROOT}/scripts/host_run_v8_17_forced_host_sim_validation.sh" 2>/dev/null; then
  recommended_entrypoint=YES
fi

residual_keepalive_processes="$(pgrep -af 'monitor_rviz_keepalive_v8_(14|14_1|17|18)\.sh' 2>/dev/null | grep -v 'audit_v8_18_ctrlc_rviz_shutdown_issue.sh' | tr '\n' ';' || true)"
[ -n "${residual_keepalive_processes}" ] || residual_keepalive_processes=NONE

fix_required=NO
[ "${recommended_entrypoint}" = "YES" ] || fix_required=YES
[ "${emergency_stop_cleans_keepalive}" = "YES" ] || fix_required=YES

cat >"${REPORT}" <<EOF
GROUND_EXPLORE_V4_V8_18_CTRLC_RVIZ_SHUTDOWN_FIX_AUDIT
root=${ROOT}
v8_17_pipeline_tee_detected=${v8_17_pipeline_tee_detected}
v8_17_ctrlc_cleanup_missing=${v8_17_ctrlc_cleanup_missing}
v8_14_keepalive_monitor_detected=${v8_14_keepalive_monitor_detected}
v8_14_1_shutdown_safe_exists=${v8_14_1_shutdown_safe_exists}
emergency_stop_cleans_keepalive=${emergency_stop_cleans_keepalive}
current_recommended_entrypoint_is_v8_18=${recommended_entrypoint}
residual_keepalive_processes=${residual_keepalive_processes}
fix_required=${fix_required}
EOF
cat "${REPORT}"
[ "${fix_required}" = "NO" ] && exit 0 || exit 1
