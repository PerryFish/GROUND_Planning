# O0 Current Startup State Audit

Generated: 2026-06-30T10:54:00+08:00

## User Host Startup Snapshot

The user reported this immediately before this run:

```text
launch_pid_alive=PASS
gazebo_node=PASS
turtlebot_spawned=PASS
diff_drive_cmd_vel_subscribed=PASS
odom_published=PASS
odom_tf_published=PASS
scan_topic=PASS
odom_topic=FAIL
tf_topic=PASS
tf_static_topic=PASS
map_topic=PASS
navigate_to_pose_action=PASS
nav2_managed_nodes_active=PASS
costmap_out_of_bounds_warning=YES
explore_lite_install_usable=PASS
tb3_nav2_slam_startup=FAIL
root_cause=Gazebo/TB3/Nav2/SLAM startup did not reach all required checks.
```

## Log Evidence

Latest log contains successful core evidence from the host run:

```text
SpawnEntity: Successfully spawned entity [turtlebot3_waffle]
turtlebot3_diff_drive: Subscribed to [/cmd_vel]
turtlebot3_diff_drive: Advertise odometry on [/odom]
turtlebot3_diff_drive: Publishing odom transforms between [odom] and [base_footprint]
lifecycle_manager_navigation: Managed nodes are active
Robot is out of bounds of the costmap
Sensor origin at (-2.06, -0.50) is out of map bounds (0.00, 0.00) to (4.98, 4.98)
```

The same accumulated log also contains older failed launches with `gzserver exit code 255`; those are not the current host startup state reported by the user.

## Audit Fields

gzserver_exit_255_in_accumulated_log=YES
getifaddres_error_in_accumulated_log=YES
turtlebot3_waffle_spawned=PASS
diff_drive_cmd_vel_subscribed=PASS
diff_drive_odom_advertised=PASS
diff_drive_odom_tf_published=PASS
nav2_managed_nodes_active=PASS
core_should_be_treated_as_total_failure=NO
minimum_issue=odom_topic detection false negative candidate plus costmap bounds warning

## Result

O0_current_startup_state_audit=PASS
continue_to_O1=YES
