# Ground Explore V4 E0 Current Runtime Audit

Generated: 2026-06-29T16:49:00+08:00

## Result

launch_pid_alive=FAIL
gazebo_alive=FAIL
turtlebot_spawned=PASS
diff_drive_cmd_vel_subscribed=PASS
odom_published=PASS
odom_tf_published=PASS
slam_toolbox_node=PASS
nav2_managed_nodes_active=PASS
map_topic=FAIL
scan_topic=FAIL
odom_topic=FAIL
tf_topic=FAIL
navigate_to_pose_action=FAIL
explore_lite_install_usable=FAIL_BEFORE_E1
costmap_out_of_bounds_warning=YES
current_root_cause=Latest log shows TB3/Gazebo/Nav2/SLAM reached a successful startup once, but the recorded launch PID is no longer alive; before E1 the v4 workspace did not contain a usable explore_lite build/source overlay.

## Evidence

`test-log/latest/tb3_nav2_slam.log` contains:

- `SpawnEntity: Successfully spawned entity [turtlebot3_waffle]`
- `turtlebot3_diff_drive`: subscribed to `/cmd_vel`
- `Advertise odometry on [/odom]`
- `Publishing odom transforms between [odom] and [base_footprint]`
- `lifecycle_manager_navigation`: `Managed nodes are active`
- `Robot is out of bounds of the costmap`
- `Sensor origin at (-2.06, -0.50) is out of map bounds (0.00, 0.00) to (4.98, 4.98)`

Current ROS CLI graph collection from this Codex process returned FastDDS socket permission errors and only `/parameter_events` and `/rosout`, so current live topic/action checks are marked FAIL instead of inferred PASS.
