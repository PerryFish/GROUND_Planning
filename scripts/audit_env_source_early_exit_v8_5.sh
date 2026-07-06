#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
REPORT="${ROOT}/reports/V8_5_AUDIT_ENV_SOURCE_EARLY_EXIT.md"
ENV_FILE="${ROOT}/scripts/env_ground_explore_host_final.sh"
V8_4_MAIN="${ROOT}/scripts/host_run_self_safe_preclean_visual_nav2_explore_v8_4.sh"
mkdir -p "${ROOT}/reports"

has_file_regex() {
  local file="$1" re="$2"
  if [ -r "${file}" ] && grep -Eq "${re}" "${file}"; then echo YES; else echo NO; fi
}

env_file_exists=NO
[ -r "${ENV_FILE}" ] && env_file_exists=YES
env_contains_exit="$(has_file_regex "${ENV_FILE}" '(^|[;&|[:space:]])exit([[:space:]]|$)')"
env_contains_return="$(has_file_regex "${ENV_FILE}" '(^|[;&|[:space:]])return([[:space:]]|$)')"
env_contains_exec="$(has_file_regex "${ENV_FILE}" '(^|[;&|[:space:]])exec([[:space:]]|$)')"
env_contains_trap="$(has_file_regex "${ENV_FILE}" '(^|[;&|[:space:]])trap([[:space:]]|$)')"
env_contains_set_e="$(has_file_regex "${ENV_FILE}" 'set[[:space:]-]+.*e|set[[:space:]]+-Eeuo[[:space:]]+pipefail')"
env_modifies_shellopts="$(has_file_regex "${ENV_FILE}" 'SHELLOPTS|BASH_ENV')"
env_contains_kill="$(has_file_regex "${ENV_FILE}" '(^|[;&|[:space:]])(kill|pkill)([[:space:]]|$)')"
env_cd_then_exit="$(has_file_regex "${ENV_FILE}" 'cd[[:space:]].*exit|exit.*cd[[:space:]]')"

v8_4_direct_source_in_parent=NO
v8_4_source_outside_stage=NO
v8_4_has_env_setup_stage=NO
v8_4_post_preclean_exit_risk=NO
if [ -r "${V8_4_MAIN}" ]; then
  grep -Eq 'source[[:space:]]+"?\$\{ROOT\}/scripts/env_ground_explore_host_final\.sh|source[[:space:]].*env_ground_explore_host_final\.sh' "${V8_4_MAIN}" && v8_4_direct_source_in_parent=YES
  grep -Eq 'run_stage[[:space:]]+env_setup' "${V8_4_MAIN}" && v8_4_has_env_setup_stage=YES
  if [ "${v8_4_direct_source_in_parent}" = "YES" ] && [ "${v8_4_has_env_setup_stage}" != "YES" ]; then
    v8_4_source_outside_stage=YES
    v8_4_post_preclean_exit_risk=YES
  fi
fi

likely_early_exit_cause="UNKNOWN"
if [ "${v8_4_source_outside_stage}" = "YES" ]; then
  likely_early_exit_cause="v8.4 sources env_ground_explore_host_final.sh directly in the parent shell after preclean and outside run_stage"
elif [ "${env_contains_exit}" = "YES" ] || [ "${env_contains_return}" = "YES" ] || [ "${env_contains_exec}" = "YES" ]; then
  likely_early_exit_cause="env file contains shell control-flow commands that can terminate or replace the caller"
else
  likely_early_exit_cause="no explicit env-file exit found, but v8.5 still needs source-safe stage guards"
fi

cat >"${REPORT}" <<EOF
# V8.5 Env Source Early Exit Audit

generated_at=$(date -Is)
root=${ROOT}
env_file=${ENV_FILE}
v8_4_main=${V8_4_MAIN}

V8_5_AUDIT_ENV_SOURCE_EARLY_EXIT_SUMMARY
root=${ROOT}
env_file_exists=${env_file_exists}
env_contains_exit=${env_contains_exit}
env_contains_return=${env_contains_return}
env_contains_exec=${env_contains_exec}
env_contains_trap=${env_contains_trap}
env_contains_set_e=${env_contains_set_e}
env_modifies_shellopts_or_bash_env=${env_modifies_shellopts}
env_contains_kill=${env_contains_kill}
env_cd_then_exit=${env_cd_then_exit}
v8_4_direct_source_in_parent=${v8_4_direct_source_in_parent}
v8_4_source_outside_stage=${v8_4_source_outside_stage}
v8_4_has_env_setup_stage=${v8_4_has_env_setup_stage}
v8_4_post_preclean_exit_risk=${v8_4_post_preclean_exit_risk}
likely_early_exit_cause=${likely_early_exit_cause}
v8_5_required=YES
EOF

cat "${REPORT}"
