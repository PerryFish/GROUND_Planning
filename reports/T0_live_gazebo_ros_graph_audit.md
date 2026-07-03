# T0 Live Gazebo ROS Graph Audit

Generated: 2026-06-30

## Audit Limitation

The current Codex execution shell cannot reliably query the live ROS graph because ROS CLI operations fail with socket permission errors. The host GUI terminal should be used for authoritative live graph verification.

## Restored Evidence

Recent logs show Nav2/local_costmap repeatedly waiting for `base_link` to `odom`, including:

- `Timed out waiting for transform from base_link to odom`
- `Invalid frame ID "odom" passed to canTransform`

This means planning was attempted before a valid Gazebo/TurtleBot3 odom TF chain existed.

## Status

gazebo_window_open_likely=YES
gzserver_alive=UNKNOWN
gzclient_alive=UNKNOWN
gazebo_ros_node=UNKNOWN
spawn_entity_service=UNKNOWN
turtlebot_spawned_by_nodes=UNKNOWN
robot_description_topic=UNKNOWN
joint_states_topic=UNKNOWN
scan_topic=UNKNOWN
odom_topic=UNKNOWN
tf_topic=UNKNOWN
tf_static_topic=UNKNOWN
map_topic=UNKNOWN
tf_odom_base_footprint=UNKNOWN
tf_base_footprint_base_link=UNKNOWN
tf_map_odom=UNKNOWN
tf_map_base=UNKNOWN
nav2_lifecycle_active=UNKNOWN
navigate_to_pose_action=UNKNOWN
rviz_robot_missing_root_cause=deferred
planning_blocked_by=tf

## Decision

Create staged visual bringup so Nav2 is not started until Gazebo factory, robot_state_publisher, TurtleBot3 spawn, `/scan`, `/odom`, `/tf`, SLAM `/map`, and `map -> odom -> base_footprint` are confirmed.
