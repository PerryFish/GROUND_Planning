#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
REPORT="${ROOT}/reports/V8_4_AUDIT_PRECLEAN_SELF_KILL.md"
mkdir -p "${ROOT}/reports"

TARGETS=(
  "scripts/host_run_no_silent_exit_visual_nav2_explore_v8_3.sh"
  "scripts/emergency_stop_ground_v8_3.sh"
  "scripts/check_process_visible_start_v8_3.sh"
  "scripts/host_run_slam_gate_fix_nav2_manual_explore_v8_2.sh"
  "scripts/emergency_stop_ground_v8_2.sh"
)

combined="$(mktemp)"
: >"${combined}"
for rel in "${TARGETS[@]}"; do
  if [ -r "${ROOT}/${rel}" ]; then
    {
      echo "### ${rel}"
      sed -n '1,260p' "${ROOT}/${rel}"
    } >>"${combined}"
  fi
done

has_regex() {
  local re="$1"
  if grep -Eq "${re}" "${combined}"; then echo YES; else echo NO; fi
}

v8_3_main_exists=NO
v8_3_emergency_exists=NO
[ -r "${ROOT}/scripts/host_run_no_silent_exit_visual_nav2_explore_v8_3.sh" ] && v8_3_main_exists=YES
[ -r "${ROOT}/scripts/emergency_stop_ground_v8_3.sh" ] && v8_3_emergency_exists=YES

danger_pkill_ground_explore="$(has_regex 'pkill[[:space:]].*-f[[:space:]].*Ground_Explore_v4')"
danger_pkill_host_run="$(has_regex 'pkill[[:space:]].*-f[[:space:]].*host_run')"
danger_pkill_bash="$(has_regex 'pkill[[:space:]].*-f[[:space:]].*bash')"
danger_pkill_scripts="$(has_regex 'pkill[[:space:]].*-f[[:space:]].*scripts/')"
danger_pkill_no_silent_exit="$(has_regex 'pkill[[:space:]].*-f[[:space:]].*no_silent_exit')"
danger_kill_process_group=NO
if grep -Eq 'kill[[:space:]][^#]*(--[[:space:]]+-|-[A-Z]+[[:space:]]+-\$?\{?PGID\}?|-\$?\{?PGID\}?)' "${combined}"; then
  danger_kill_process_group=YES
fi
danger_pgrep_ground_direct_kill=NO
if grep -Eq 'pgrep[[:space:]].*-a?f[[:space:]].*Ground_Explore_v4' "${combined}" && grep -Eq 'kill[[:space:]]+-?(TERM|KILL)?[[:space:]]*"\$?\{?pid\}?"?' "${combined}"; then
  danger_pgrep_ground_direct_kill=YES
fi

excludes_current_pid=NO
if grep -Eq 'SELF_PID|CALLER_PID|MAIN_PID|CLEAN_PID|\$\$|PPID' "${combined}"; then
  excludes_current_pid=YES
fi
has_preclean_mode="$(has_regex 'preclean')"
has_exit_trap_emergency=NO
if grep -Eq "trap .*EXIT" "${combined}" && grep -Eq "emergency_stop" "${combined}"; then
  has_exit_trap_emergency=YES
fi
has_self_safe_exclude=NO
if grep -Eq 'SELF_SAFE_EXCLUDE_PID_LIST' "${combined}"; then
  has_self_safe_exclude=YES
fi

likely_self_kill_cause="UNKNOWN"
if grep -Eq 'pgrep[[:space:]].*-f[[:space:]].*Ground_Explore_v4' "${combined}"; then
  likely_self_kill_cause="v8_3 emergency_stop scans Ground_Explore_v4 command lines and can include the active host_run script"
elif [ "${danger_pkill_ground_explore}" = "YES" ]; then
  likely_self_kill_cause="broad pkill Ground_Explore_v4 pattern"
elif [ "${danger_kill_process_group}" = "YES" ]; then
  likely_self_kill_cause="process group kill can terminate caller terminal group"
else
  likely_self_kill_cause="no single static cause proven; v8_4 still required for explicit PID exclusions"
fi

cat >"${REPORT}" <<EOF
# V8.4 Preclean Self Kill Audit

generated_at=$(date -Is)
root=${ROOT}

Audited files:
$(for rel in "${TARGETS[@]}"; do if [ -r "${ROOT}/${rel}" ]; then echo "- ${rel}: YES"; else echo "- ${rel}: NO"; fi; done)

Key finding: v8.3 preclean delegates to emergency stop, and that script scans broad command lines. This can match the currently running host script before it has a chance to export a final package.

V8_4_AUDIT_PRECLEAN_SELF_KILL_SUMMARY
root=${ROOT}
v8_3_main_exists=${v8_3_main_exists}
v8_3_emergency_exists=${v8_3_emergency_exists}
danger_pkill_ground_explore=${danger_pkill_ground_explore}
danger_pkill_host_run=${danger_pkill_host_run}
danger_pkill_bash=${danger_pkill_bash}
danger_pkill_scripts=${danger_pkill_scripts}
danger_pkill_no_silent_exit=${danger_pkill_no_silent_exit}
danger_kill_process_group=${danger_kill_process_group}
danger_pgrep_ground_direct_kill=${danger_pgrep_ground_direct_kill}
excludes_current_pid=${excludes_current_pid}
emergency_has_preclean_mode=${has_preclean_mode}
trap_exit_calls_emergency=${has_exit_trap_emergency}
has_SELF_SAFE_EXCLUDE_PID_LIST=${has_self_safe_exclude}
likely_self_kill_cause=${likely_self_kill_cause}
v8_4_required=YES
EOF

cat "${REPORT}"
rm -f "${combined}"
