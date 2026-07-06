# H0 Visual Segfault Audit

Generated: 2026-06-30

## Observed Result

The host GUI run of `scripts/run_tb3_nav2_slam_visual_clean.sh` crashed at the `ros2 launch nav2_bringup tb3_simulation_launch.py slam:=True headless:=False use_rviz:=False` command with a segmentation fault.

The latest summary still showed `gzserver_alive=PASS` and `gzclient_alive=PASS`, but the ROS graph was not alive:

- `gazebo_node=FAIL`
- `spawn_entity_service=FAIL`
- `turtlebot_spawned=FAIL`
- `robot_state_publisher=FAIL`
- `scan_topic=FAIL`
- `odom_topic=FAIL`
- `tf_topic=FAIL`
- `map_topic=FAIL`
- `nav2_lifecycle_active=FAIL`
- `navigate_to_pose_action=FAIL`

## Audit Fields

ros2_launch_segfault=YES
segfault_command=ros2 launch nav2_bringup tb3_simulation_launch.py slam:=True headless:=False use_rviz:=False
fastdds_udp_only_enabled=YES
script_overrides_HOME=YES
script_overrides_XAUTHORITY=NO
script_overrides_XDG_RUNTIME_DIR=NO
a_dwa_pollution_removed=YES
likely_segfault_cause=The previous clean visual script changed GUI process environment state by overriding HOME/ROS_HOME/ROS_LOG_DIR and enabled FastDDS UDP-only XML by default; that combination likely destabilized ros2 launch/Gazebo/RViz in the host GUI session.
must_create_pristine_visual_v2=YES

## Decision

Create a separate host GUI pristine visual v2 chain that preserves the real GUI user environment, removes A_DWA path pollution, disables FastDDS UDP-only XML by default, starts Gazebo/Nav2/SLAM separately from RViz, and treats residual Gazebo processes as insufficient unless the ROS graph and TF checks pass.
