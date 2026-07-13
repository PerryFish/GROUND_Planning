# Jetson Nano ROS2 Interface Requirements

These are the minimum ROS2 interfaces required before the V8.18 simulation baseline can be adapted for safe real robot path planning validation.

## Required Topics

| topic | type | source | requirement | notes |
| --- | --- | --- | --- | --- |
| `/scan` | `sensor_msgs/msg/LaserScan` | LiDAR driver | Stable >=5Hz, recommended >=10Hz | Required for 2D SLAM and Nav2 obstacle layer. |
| `/odom` | `nav_msgs/msg/Odometry` | Base driver or `robot_localization` | Recommended >=20Hz | Must use correct child frame and covariance. |
| `/tf` | `tf2_msgs/msg/TFMessage` | SLAM, odom, robot_state_publisher | Continuous dynamic transforms | Required tree must stay connected. |
| `/tf_static` | `tf2_msgs/msg/TFMessage` | robot_state_publisher/static broadcasters | Static sensor transforms | LiDAR/camera/IMU frames must be fixed. |
| `/cmd_vel_nav` | `geometry_msgs/msg/Twist` | Nav2 | Raw navigation output | Must not connect directly to motors. |
| `/cmd_vel_safe` | `geometry_msgs/msg/Twist` | mux/safety filter | Limited and checked command | Output after limiter, estop, deadman, collision monitor. |
| `/cmd_vel` | `geometry_msgs/msg/Twist` | Final base interface | Must be safe-chain output only | Confirm whether base driver expects this name. |
| `/map` | `nav_msgs/msg/OccupancyGrid` | SLAM Toolbox | Stable map updates | Required by Nav2 global costmap. |

## Optional Topics

| topic | type | source | notes |
| --- | --- | --- | --- |
| `/imu` | `sensor_msgs/msg/Imu` | IMU driver | Recommended for odom fusion. |
| `/stereo/left/image_raw` | `sensor_msgs/msg/Image` | Stereo driver | Optional in first 2D LiDAR stage. |
| `/stereo/right/image_raw` | `sensor_msgs/msg/Image` | Stereo driver | Optional in first 2D LiDAR stage. |
| `/stereo/left/camera_info` | `sensor_msgs/msg/CameraInfo` | Stereo driver | Required for calibrated stereo. |
| `/stereo/right/camera_info` | `sensor_msgs/msg/CameraInfo` | Stereo driver | Required for calibrated stereo. |
| `/stereo/depth` | depth image | Stereo depth node | Only if using stereo obstacles. |
| `/stereo/points` or `/camera/depth/points` | `sensor_msgs/msg/PointCloud2` | Stereo depth node | Costly on Nano; validate load first. |

## Required Services And Actions

| interface | purpose | requirement |
| --- | --- | --- |
| Nav2 lifecycle services | Bring up, configure, activate, deactivate Nav2 | Must be reachable and stable. |
| `NavigateToPose` action | Manual goal and return-home navigation | Must be tested in dry-run before motor connection. |
| Clear costmap services | Recovery and obstacle clearing | Must work before exploration. |
| `slam_toolbox` services | Save map, serialize/deserialize, lifecycle if used | Needed for mapping workflow. |

## Required Frames

| frame | role | requirement |
| --- | --- | --- |
| `map` | Global map frame | Published by SLAM or localization. |
| `odom` | Local odom frame | Continuous and drift-tolerant. |
| `base_link` | Robot body frame | URDF root or main body frame. |
| `base_footprint` | 2D planar base frame | Useful for Nav2; must not conflict with `base_link`. |
| `laser` | LiDAR frame | Static transform from base. |
| `camera_link` | Stereo camera body | Static transform from base. |
| `left_camera_frame` | Left optical/body frame | Calibrated camera TF. |
| `right_camera_frame` | Right optical/body frame | Calibrated camera TF. |
| `imu_link` | IMU frame | Static transform from base. |

Required TF chain:

```text
map -> odom
odom -> base_link or base_footprint
base_link/base_footprint -> laser
base_link -> camera_link
base_link -> imu_link
```

The tree must be connected, non-duplicated, and free of conflicting publishers before motion.

