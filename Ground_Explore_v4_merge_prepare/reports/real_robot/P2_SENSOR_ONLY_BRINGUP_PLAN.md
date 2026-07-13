# P2 Sensor-Only Bringup Plan

stage=GROUND_EXPLORE_V4_P2_SENSOR_ONLY_BRINGUP_DRY_RUN
root=/home/nuaa/ZHY/Ground_Explore_v4
algorithm_modified=NO
active_control_enabled=NO
real_cmd_vel_published=NO

## Goal

P2 verifies the real robot sensor interface in read-only mode. It checks the ROS graph, `/scan`, `/odom`, `/tf`, `/tf_static`, optional `/imu`, TF availability, topic frequency, and frame IDs.

P2 is not a motion test. The robot must not move, and no script in this stage may publish `/cmd_vel` or `/cmd_vel_nav`.

## Allowed

- Read ROS graph.
- Read topic list, type, info, and hz.
- Subscribe to one or more `/scan`, `/odom`, `/imu`, `/tf`, and `/tf_static` messages.
- Check TF transforms.
- Generate reports.

## Forbidden

- Start Gazebo.
- Start Nav2 active control.
- Start explore_lite.
- Publish `/cmd_vel` or `/cmd_vel_nav`.
- Run real active-control launch files.
- Connect a command path that can move the robot.

## User Setup Before Runtime Audit

The user should start the real robot sensor drivers manually, but not autonomous navigation:

- LiDAR driver;
- odom/base driver in read-only, motor-disabled, robot-lifted, or command-disconnected mode;
- optional IMU driver;
- real robot `robot_state_publisher` or static TF publishers.

## P2 Pass Criteria

P2 can recommend P3 only if:

- `/scan` exists, is `sensor_msgs/msg/LaserScan`, and meets minimum hz;
- `/odom` exists, is `nav_msgs/msg/Odometry`, and meets minimum hz;
- `/tf` and `/tf_static` exist;
- `odom->base_link` or `odom->base_footprint` exists;
- `base_link/base_footprint->laser/base_scan/laser_frame` exists;
- scan and odom frame IDs match the expected TF frames;
- no real command velocity is published.

After P2 passes, the next stage is P3 TF/odom/SLAM dry-run. P3 still must not enable active control.
