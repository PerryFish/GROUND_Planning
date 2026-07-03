# R3 Branch 2 Core Restart

Generated: 2026-06-30T10:35:30+08:00

## Branch Reason

`explore_lite` is visible and launch-visible, but Gazebo/TB3/Nav2/SLAM core was not online with required topics/actions.

## Command Executed

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4
bash scripts/run_tb3_nav2_slam.sh
```

This script performs a bounded startup and 60 second self-check. It is not the 300 second validation.

## Result

Recovered from `test-log/latest/tb3_nav2_slam_startup_summary.md`:

```text
Generated: 2026-06-30T10:31:11+08:00
pid=26
launch_pid_alive=PASS
gazebo_node=FAIL
turtlebot_spawned=FAIL
diff_drive_cmd_vel_subscribed=FAIL
odom_published=FAIL
odom_tf_published=FAIL
scan_topic=FAIL
odom_topic=FAIL
tf_topic=FAIL
tf_static_topic=FAIL
map_topic=FAIL
navigate_to_pose_action=FAIL
nav2_managed_nodes_active=PASS
costmap_out_of_bounds_warning=NO
explore_lite_install_usable=PASS
tb3_nav2_slam_startup=FAIL
root_cause=Gazebo/TB3/Nav2/SLAM startup did not reach all required checks.
```

Log evidence:

```text
[ERROR] [gzserver-1]: process has died [pid 39, exit code 255, cmd 'gzserver -s libgazebo_ros_init.so -s libgazebo_ros_factory.so /opt/ros/humble/share/nav2_bringup/worlds/world_only.model'].
Timed out waiting for transform from base_link to odom ... Invalid frame ID "odom"
```

## R3 Decision

core_restart=FAIL
manual_goal_retest=NOT_RUN
explore_lite_retest=NOT_RUN
reason_not_continue=core did not produce Gazebo/TB3 odom/scan/tf/map, so manual goal and explore goal validation would be invalid.
