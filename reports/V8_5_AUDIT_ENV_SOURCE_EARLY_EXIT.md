# V8.5 Env Source Early Exit Audit

generated_at=2026-07-02T10:39:20+08:00
root=/home/nuaa/ZHY/Ground_Explore_v4
env_file=/home/nuaa/ZHY/Ground_Explore_v4/scripts/env_ground_explore_host_final.sh
v8_4_main=/home/nuaa/ZHY/Ground_Explore_v4/scripts/host_run_self_safe_preclean_visual_nav2_explore_v8_4.sh

V8_5_AUDIT_ENV_SOURCE_EARLY_EXIT_SUMMARY
root=/home/nuaa/ZHY/Ground_Explore_v4
env_file_exists=YES
env_contains_exit=NO
env_contains_return=NO
env_contains_exec=NO
env_contains_trap=NO
env_contains_set_e=YES
env_modifies_shellopts_or_bash_env=NO
env_contains_kill=NO
env_cd_then_exit=NO
v8_4_direct_source_in_parent=YES
v8_4_source_outside_stage=YES
v8_4_has_env_setup_stage=NO
v8_4_post_preclean_exit_risk=YES
likely_early_exit_cause=v8.4 sources env_ground_explore_host_final.sh directly in the parent shell after preclean and outside run_stage
v8_5_required=YES
