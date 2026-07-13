# ESTOP1 V5 Interrupt And Loop Fix

Generated: 2026-07-01

v5_interrupt_loop_fix=PASS
v5_default_pose_search_disabled=PASS
emergency_stop_script=/home/nuaa/ZHY/Ground_Explore_v4/scripts/emergency_stop_ground_explore_v4.sh
fixed_main_script=/home/nuaa/ZHY/Ground_Explore_v4/scripts/host_run_pose_search_visual_explore_v5.sh
fixed_search_script=/home/nuaa/ZHY/Ground_Explore_v4/scripts/search_safe_tb3_spawn_pose_v5.sh

Root cause: v5 started Gazebo from a candidate loop and Ctrl+C only finalized reports; it did not reliably stop child launch processes before the loop/finalizer path continued.

Changes:

- Added CHILD_PIDS tracking and cleanup_children for v5 main/search scripts.
- Ctrl+C/TERM now call cleanup, then finalizer, then exit with 130/143.
- Default candidate count is now one.
- Multi-pose search is disabled unless GROUND_EXPLORE_ENABLE_POSE_SEARCH=1 is explicitly set.
- pose_stability=UNKNOWN is non-blocking when spawn evidence, /scan, /odom, and odom TF log evidence are present.
- Only numeric pose_stable=FAIL is treated as a reason to try another pose, and only when explicit pose search is enabled.
