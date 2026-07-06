# P1 Real Interface Audit And Topic Mapping

stage=GROUND_EXPLORE_V4_P1_REAL_INTERFACE_AUDIT_AND_TOPIC_MAPPING
root=/home/nuaa/ZHY/Ground_Explore_v4
simulation_stable_version=V8.14
algorithm_modified=NO
gazebo_runtime_test_performed=NO
rviz_runtime_test_performed=NO
real_robot_connected=NO
real_cmd_vel_published=NO
active_control_enabled=NO
dry_run_only=YES

## Current Active-Control Readiness

The current code must not be used for direct real robot active control. V8.14 is a stable Gazebo/TurtleBot3 simulation chain that starts Gazebo, uses TurtleBot3 simulation robot description, relies on `use_sim_time=true`, expects simulated `/scan` and `/odom`, and can produce Nav2 `/cmd_vel` without a verified real safety chain.

Main active-control blockers:

- no confirmed real chassis/base driver;
- no confirmed real LiDAR, odom, IMU, URDF, or static TF profile;
- no calibrated real footprint, velocity, acceleration, obstacle range, or inflation parameters;
- no verified hardware E-stop, cmd_vel mux, deadman switch, collision monitor, or command timeout chain;
- current `emergency_stop_ground_v8_14.sh` is simulation cleanup, not a hardware safety mechanism.

## Real Dry-Run Entry Conditions

The project can enter real dry-run only after topic mapping is filled in and the real robot is brought up in sensor-only or motor-disabled mode.

Dry-run requirements:

| requirement | status |
|---|---|
| `use_sim_time=false` profile | TEMPLATE_CREATED |
| no Gazebo startup | REQUIRED |
| no Nav2 active control | REQUIRED |
| no real `/cmd_vel` publish | REQUIRED |
| `/scan` topic identified | USER_INPUT_REQUIRED |
| `/odom` topic identified | USER_INPUT_REQUIRED |
| `/tf` and `/tf_static` available | USER_INPUT_REQUIRED |
| real base frame and laser frame identified | USER_INPUT_REQUIRED |
| physical base not subscribed to dry-run Nav2 output | REQUIRED |

## Required User Inputs

| input | required_detail |
|---|---|
| robot model | chassis name, drive type, wheelbase/track width, footprint |
| base driver | ROS2 package/launch, odom topic, cmd topic, command timeout behavior |
| LiDAR | model, ROS2 driver, topic, frame_id, scan rate, range |
| odom source | wheel odom, visual odom, IMU/EKF, covariance availability |
| IMU | present or absent, topic, frame_id, driver |
| base frame | `base_link` or `base_footprint`, actual TF source |
| laser frame | exact frame_id in LaserScan and static transform |
| cmd_vel interface | physical base subscriber topic and expected Twist limits |
| hardware E-stop | existence, wiring, tested stop behavior |
| cmd_vel mux | package/config, input priorities, output topic |
| bumper/collision sensor | bumper, depth, collision monitor, or LiDAR-only stop |
| compute platform | NUC/Jetson/laptop, CPU/RAM, OS, ROS domain |
| network | single-machine, wired, Wi-Fi, DDS discovery constraints |

## Initial Topic Mapping

| role | default_template_topic | real_robot_confirmation_needed |
|---|---|---|
| 2D LiDAR scan | `/scan` | exact topic, type `sensor_msgs/msg/LaserScan`, frame_id, hz |
| odometry | `/odom` | exact topic, type `nav_msgs/msg/Odometry`, frame_id/child_frame_id |
| optional IMU | `/imu` | present or optional missing, type, frame_id |
| TF dynamic | `/tf` | `odom->base` and optional `map->odom` |
| TF static | `/tf_static` | `base->laser`, optional `base->imu_link` |
| map | `/map` | provided by SLAM during mapping |
| map updates | `/map_updates` | optional for SLAM/explore |
| Nav2 command input | `/cmd_vel_nav` | dry-run only or mux input |
| physical command output | `/cmd_vel` | must be locked until safety chain is verified |

## P2 Sensor-Only Bringup Preparation

P2 should only start real sensors and base-state publishing with motor output disabled. It should not start Gazebo, RViz, Nav2, SLAM active mapping, explore_lite, or any `/cmd_vel` publisher.

P2 acceptance checklist:

- `/scan` exists, has correct type, hz, and frame_id;
- `/odom` exists, has correct type, hz, frame_id, and child_frame_id;
- `/tf` and `/tf_static` exist;
- `odom->base_link` or `odom->base_footprint` is available;
- `base_link/base_footprint->laser` is available;
- optional `/imu` and `base->imu_link` are documented;
- rosbag2 records core topics for offline inspection;
- physical robot remains stationary.
