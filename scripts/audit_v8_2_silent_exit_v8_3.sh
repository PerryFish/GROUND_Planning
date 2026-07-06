#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
REPORT="${ROOT}/reports/V8_3_AUDIT_V8_2_SILENT_EXIT.md"
MAIN="${ROOT}/scripts/host_run_slam_gate_fix_nav2_manual_explore_v8_2.sh"
mkdir -p "${ROOT}/reports"

yesno_grep() { grep -Eq "$1" "$2" 2>/dev/null && echo YES || echo NO; }
exists=NO; [ -r "${MAIN}" ] && exists=YES
has_shebang=NO; [ "${exists}" = YES ] && head -1 "${MAIN}" | grep -q '^#!' && has_shebang=YES
has_set_e="$(yesno_grep 'set .*e' "${MAIN}")"
has_err_trap="$(yesno_grep 'trap .*ERR|on_err' "${MAIN}")"
has_main_def="$(yesno_grep '^[[:space:]]*main[[:space:]]*\\(\\)' "${MAIN}")"
has_main_call="$(yesno_grep 'main[[:space:]]*(\"\\$@\")?$' "${MAIN}")"
has_top_exit="$(yesno_grep '^[[:space:]]*(return|exit)[[:space:]]+0' "${MAIN}")"
has_bash_source_gate="$(yesno_grep 'BASH_SOURCE.*!=.*\\$0|\\$0.*BASH_SOURCE' "${MAIN}")"
has_stage_echo="$(yesno_grep 'STAGE_START|\\[V8\\.2\\]|echo .*stage|write_stage' "${MAIN}")"
has_console_tee="$(yesno_grep 'tee .*console|exec >.*tee' "${MAIN}")"
has_run_dir="$(yesno_grep 'RUN_DIR=.*test-log|ln -s .*latest' "${MAIN}")"
has_final_echo="$(yesno_grep 'FINAL_SUMMARY=|DEBUG_PACKAGE=' "${MAIN}")"
summary_count="$(find "${ROOT}/test-log" -path '*slam_gate_fix_nav2_manual_explore_v8_2*' -name 'SLAM_GATE_FIX_NAV2_MANUAL_EXPLORE_V8_2_FINAL_SUMMARY.md' 2>/dev/null | wc -l | tr -d ' ')"

causes=()
[ "${has_console_tee}" = NO ] && causes+=("NO_CONSOLE_TEE")
[ "${has_stage_echo}" = NO ] && causes+=("NO_VISIBLE_STAGE_ECHO")
[ "${has_err_trap}" = NO ] && causes+=("NO_ERR_TRAP")
[ "${has_final_echo}" = NO ] && causes+=("NO_FINAL_PATH_ECHO")
[ "${summary_count}" = "0" ] && causes+=("NO_V8_2_SUMMARY_OBSERVED")
[ "${has_top_exit}" = YES ] && causes+=("TOP_LEVEL_EXIT_OR_RETURN")
[ "${has_bash_source_gate}" = YES ] && causes+=("BASH_SOURCE_GATE_PRESENT")
cause_text="${causes[*]:-UNKNOWN}"

cat >"${REPORT}" <<EOF
# V8.3 Audit V8.2 Silent Exit

Generated: $(date -Is)

V8_3_AUDIT_V8_2_SILENT_EXIT_SUMMARY
root=${ROOT}
v8_2_main_exists=${exists}
v8_2_has_shebang=${has_shebang}
v8_2_has_set_e=${has_set_e}
v8_2_has_err_trap=${has_err_trap}
v8_2_has_main_call=$([ "${has_main_def}" = YES ] && echo "${has_main_call}" || echo UNKNOWN)
v8_2_has_top_exit_or_return_0=${has_top_exit}
v8_2_has_bash_source_gate=${has_bash_source_gate}
v8_2_has_stage_echo=${has_stage_echo}
v8_2_has_console_tee=${has_console_tee}
v8_2_creates_run_dir_latest=${has_run_dir}
v8_2_summary_count=${summary_count}
v8_2_has_echo_FINAL_SUMMARY=${has_final_echo}
v8_2_possible_silent_exit_causes=${cause_text}
v8_3_required=YES

The v8.2 script did not provide early visible console output or tee-backed stage logging. V8.3 must print immediately, tee all output, trap ERR/INT/EXIT, and always emit final summary/package paths.
EOF
cat "${REPORT}"
