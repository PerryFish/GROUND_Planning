# Ground Explore V4 E3 TB3 Startup Truthful Status Fix

Generated: 2026-06-29T16:45:30+08:00

## Result

run_tb3_nav2_slam_updated=PASS
clean_gazebo_model_path_enabled=PASS
startup_summary_created_by_script=PASS_WHEN_SCRIPT_RUNS
tb3_nav2_slam_startup=PARTIAL
root_cause=The script now performs a 60 second post-launch self-check and writes a truthful summary; current latest launch PID is not alive, while earlier log evidence shows TB3/Gazebo/Nav2/SLAM reached active state.

## Changes

- `scripts/run_tb3_nav2_slam.sh` sets `GROUND_EXPLORE_CLEAN_GAZEBO_PATH=1` before loading the environment.
- It launches `tb3_simulation_launch.py` with `slam:=True headless:=True use_rviz:=False`.
- If that exits early, it retries without `use_rviz`.
- It waits up to 60 seconds for spawn, topics, `/navigate_to_pose`, and Nav2 managed nodes.
- It writes `/home/nuaa/ZHY/Ground_Explore_v4/test-log/latest/tb3_nav2_slam_startup_summary.md`.

## Summary Fields

The new summary contains:

```text
launch_pid_alive
gazebo_node
turtlebot_spawned
diff_drive_cmd_vel_subscribed
odom_published
odom_tf_published
scan_topic
odom_topic
tf_topic
tf_static_topic
map_topic
navigate_to_pose_action
nav2_managed_nodes_active
costmap_out_of_bounds_warning
explore_lite_install_usable
tb3_nav2_slam_startup
root_cause
```
