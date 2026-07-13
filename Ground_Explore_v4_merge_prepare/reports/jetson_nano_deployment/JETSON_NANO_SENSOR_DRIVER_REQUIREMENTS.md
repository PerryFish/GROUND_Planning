# Jetson Nano Sensor Driver Requirements

## LiDAR

Required information:

| item | requirement |
| --- | --- |
| Model | Identify exact LiDAR model and firmware. |
| Interface | USB, serial, or Ethernet; record device path, baud, or IP. |
| Driver | ROS2 Humble driver must publish `sensor_msgs/msg/LaserScan`. |
| Topic | Default target is `/scan`. |
| Frame ID | Default target is `laser`; must match TF. |
| Scan angle | Record usable field of view and blind sector. |
| Range | Record min/max range and reliable indoor range. |
| Frequency | Stable >=5Hz, recommended >=10Hz. |
| Mounting height | Measure from floor to LiDAR scan plane. |
| Static TF | Publish base-to-laser transform from URDF or static transform. |

LiDAR is the recommended primary sensor for first-stage 2D SLAM and 2D Nav2 on Jetson Nano.

## Stereo Camera

Required information:

| item | requirement |
| --- | --- |
| Model | Identify exact stereo camera model. |
| Interface | USB or CSI. |
| ROS2 driver | Confirm Humble support. |
| Image topics | Left/right raw or rectified topics. |
| Camera info | Required for calibrated processing. |
| Depth/points | Required only if using stereo obstacles. |
| Camera TF | Static transform from base to camera. |
| Calibration | Intrinsics/extrinsics must be valid. |
| Performance | Monitor CPU, RAM, temperature, frame drops. |

First-stage path planning can use 2D LiDAR only. The stereo camera can initially be used for recording, visualization, or later perception. If it is used as an obstacle source, depth image or `PointCloud2` output must be validated, and Jetson Nano performance risk becomes high.

## IMU

An IMU is strongly recommended. It can improve odom stability when fused with wheel odom via `robot_localization`. Confirm topic name, frame ID, orientation convention, covariance, and update frequency.

## Encoders

Wheel encoders are the foundation of base odometry. The base driver or a fusion node must publish `/odom` with correct `header.frame_id`, `child_frame_id`, twist, pose, covariance, and timestamp behavior.

## Base Driver

The base driver must be fully characterized before Nav2 control:

- Whether it receives `geometry_msgs/msg/Twist`.
- Which topic it subscribes to.
- Whether it has a command timeout.
- Maximum linear speed, angular speed, acceleration, and braking behavior.
- Whether zero command stops immediately.
- Whether communication loss stops motors automatically.
- Whether hardware estop disables motion independent of ROS.

The base driver must receive commands only after the safety chain has produced `/cmd_vel_safe` or an equivalent safe final command.

