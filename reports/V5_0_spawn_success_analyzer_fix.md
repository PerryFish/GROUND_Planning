# V5-0 Spawn Success Analyzer Fix

Generated: 2026-07-01T15:43:44+08:00

run_dir=/home/nuaa/ZHY/Ground_Explore_v4/test-log/20260701_154225_official_safe_pose_tf_visual_explore_v7
spawn_success=PASS
spawn_evidence_count=4
log_spawn_success=NO
gazebo_model_found_runtime=FAIL
scan_runtime=PASS
odom_runtime=PASS
joint_states_runtime=PASS
plugin_node_runtime=PASS
cmd_vel_runtime=FAIL
spawn_log_missing_but_runtime_topics_present=YES

The analyzer now requires at least two independent spawn/runtime evidence classes and no longer reports complete spawn failure when scan and odom are both present.
