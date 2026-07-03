# V8.4 Preclean Self Kill Audit

generated_at=2026-07-02T10:17:37+08:00
root=/home/nuaa/ZHY/Ground_Explore_v4

Audited files:
- scripts/host_run_no_silent_exit_visual_nav2_explore_v8_3.sh: YES
- scripts/emergency_stop_ground_v8_3.sh: YES
- scripts/check_process_visible_start_v8_3.sh: YES
- scripts/host_run_slam_gate_fix_nav2_manual_explore_v8_2.sh: YES
- scripts/emergency_stop_ground_v8_2.sh: YES

Key finding: v8.3 preclean delegates to emergency stop, and that script scans broad command lines. This can match the currently running host script before it has a chance to export a final package.

V8_4_AUDIT_PRECLEAN_SELF_KILL_SUMMARY
root=/home/nuaa/ZHY/Ground_Explore_v4
v8_3_main_exists=YES
v8_3_emergency_exists=YES
danger_pkill_ground_explore=NO
danger_pkill_host_run=NO
danger_pkill_bash=NO
danger_pkill_scripts=NO
danger_pkill_no_silent_exit=NO
danger_kill_process_group=NO
danger_pgrep_ground_direct_kill=YES
excludes_current_pid=YES
emergency_has_preclean_mode=YES
trap_exit_calls_emergency=YES
has_SELF_SAFE_EXCLUDE_PID_LIST=NO
likely_self_kill_cause=v8_3 emergency_stop scans Ground_Explore_v4 command lines and can include the active host_run script
v8_4_required=YES
