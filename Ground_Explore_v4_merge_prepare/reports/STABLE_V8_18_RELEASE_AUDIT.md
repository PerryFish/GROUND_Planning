# Stable V8.18 Release Audit

GROUND_EXPLORE_V4_STABLE_V8_18_RELEASE_AUDIT

root=/home/nuaa/ZHY/Ground_Explore_v4
stable_version=V8.18
stable_name=ground_explore_v4_stable_v8_18_ctrlc_rviz_shutdown_safe
repo_url=https://github.com/PerryFish/GROUND_Planning.git
main_run_script=scripts/host_run_v8_18_forced_host_sim_validation_shutdown_safe.sh
emergency_stop_script=scripts/emergency_stop_ground_v8_18.sh
algorithm_modified=NO
nav2_main_params_modified=NO
slam_algorithm_modified=NO
explore_lite_core_modified=NO
gazebo_world_modified=NO
gazebo_runtime_test_performed=NO
rviz_runtime_test_performed=NO
real_robot_connected=NO
real_cmd_vel_published=NO

## Release Scope

V8.18 is a stable Gazebo simulation release. It preserves the V8.14 validated simulation exploration baseline and adds shutdown-safe RViz keepalive handling for Ctrl+C and normal exit paths.

## Required User Commands

Run:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4 && FORCE_HOST_VALIDATION=YES bash scripts/host_run_v8_18_forced_host_sim_validation_shutdown_safe.sh
```

Emergency stop:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/emergency_stop_ground_v8_18.sh
```

## Real Robot Gate

This branch must not be used for direct real vehicle active control. Real robot work requires later P1/P2/P3 validation for sensors, TF, odom, safety limits, emergency stop behavior, and command-chain safety.

