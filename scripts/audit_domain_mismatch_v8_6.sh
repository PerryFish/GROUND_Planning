#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
REPORT="${ROOT}/reports/V8_6_AUDIT_DOMAIN_MISMATCH_AND_AUTOCLOSE.md"
LATEST="${ROOT}/test-log/latest"
RUN_DIR="${LATEST}"
if [ -L "${RUN_DIR}" ]; then RUN_DIR="$(readlink -f "${RUN_DIR}")"; fi
mkdir -p "${ROOT}/reports"

V85_MAIN="${ROOT}/scripts/host_run_source_safe_visual_nav2_explore_v8_5.sh"
V81_SEARCH="${ROOT}/scripts/search_stable_lock_pose_v8_1.sh"
V85_ENV_SETUP="${ROOT}/scripts/source_safe_env_setup_v8_5.sh"
SAFE_ENV="${RUN_DIR}/source_safe_env_v8_5.env"
SEARCH_LOG="${RUN_DIR}/logs/search_v8_1_env_source.log"
SUMMARY="${RUN_DIR}/SOURCE_SAFE_VISUAL_NAV2_EXPLORE_V8_5_FINAL_SUMMARY.md"

getv() {
  local f="$1" k="$2" d="${3:-UNKNOWN}" v
  v="$(grep -h "^${k}=" "${f}" 2>/dev/null | tail -1 | cut -d= -f2- || true)"
  [ -n "${v}" ] && echo "${v}" || echo "${d}"
}

v8_5_gazebo_started="$(getv "${SUMMARY}" gazebo_started_once NO)"
[ "${v8_5_gazebo_started}" = "YES" ] || v8_5_gazebo_started=NO
v8_5_main_spawn_service="$(getv "${SUMMARY}" spawn_service UNKNOWN)"
v8_5_stable_lock_failure_class="$(getv "${RUN_DIR}/stable_lock_pose_search_v8_1_summary.md" failure_class "$(getv "${SUMMARY}" failure_class UNKNOWN)")"
v8_1_search_sources_old_env=NO
grep -Eq 'source[[:space:]].*env_ground_explore_host_final\.sh' "${V81_SEARCH}" 2>/dev/null && v8_1_search_sources_old_env=YES
v8_1_search_exports_domain=NO
grep -Eq 'export[[:space:]]+ROS_DOMAIN_ID=' "${V81_SEARCH}" 2>/dev/null && v8_1_search_exports_domain=YES
v8_1_search_log_ros_domain_id="$(getv "${SEARCH_LOG}" ROS_DOMAIN_ID UNKNOWN)"
v8_5_safe_env_ros_domain_id="$(grep -h '^export ROS_DOMAIN_ID=' "${SAFE_ENV}" 2>/dev/null | tail -1 | sed 's/^export ROS_DOMAIN_ID=//' || true)"
[ -n "${v8_5_safe_env_ros_domain_id}" ] || v8_5_safe_env_ros_domain_id=UNKNOWN
domain_mismatch_confirmed=NO
if [ "${v8_1_search_log_ros_domain_id}" != "UNKNOWN" ] && [ "${v8_5_safe_env_ros_domain_id}" != "UNKNOWN" ] && [ "${v8_1_search_log_ros_domain_id}" != "${v8_5_safe_env_ros_domain_id}" ]; then
  domain_mismatch_confirmed=YES
fi
stable_lock_service_false_fail=NO
if [ "${v8_5_main_spawn_service}" = "PASS" ] && [ "${v8_5_stable_lock_failure_class}" = "SPAWN_ENTITY_SERVICE_UNAVAILABLE" ]; then
  stable_lock_service_false_fail=YES
fi
v8_5_autoclose_after_failure=NO
if grep -Eq 'on_err\(\)|run_internal_emergency' "${V85_MAIN}" 2>/dev/null && grep -Eq 'run_stage stable_lock' "${V85_MAIN}" 2>/dev/null; then
  v8_5_autoclose_after_failure=YES
fi

cat >"${REPORT}" <<EOF
# V8.6 Domain Mismatch And Autoclose Audit

generated_at=$(date -Is)
root=${ROOT}
latest_run_dir=${RUN_DIR}

V8_6_AUDIT_DOMAIN_MISMATCH_SUMMARY
root=${ROOT}
v8_5_gazebo_started=${v8_5_gazebo_started}
v8_5_main_spawn_service=${v8_5_main_spawn_service}
v8_5_stable_lock_failure_class=${v8_5_stable_lock_failure_class}
v8_1_search_sources_old_env=${v8_1_search_sources_old_env}
v8_1_search_exports_domain=${v8_1_search_exports_domain}
v8_1_search_log_ros_domain_id=${v8_1_search_log_ros_domain_id}
v8_5_safe_env_ros_domain_id=${v8_5_safe_env_ros_domain_id}
domain_mismatch_confirmed=${domain_mismatch_confirmed}
stable_lock_service_false_fail=${stable_lock_service_false_fail}
v8_5_autoclose_after_failure=${v8_5_autoclose_after_failure}
v8_6_required=YES
EOF
cat "${REPORT}"
