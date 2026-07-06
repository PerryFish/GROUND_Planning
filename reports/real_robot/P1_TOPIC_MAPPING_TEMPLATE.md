# P1 Topic Mapping Template

Source template: `config/real_robot/real_robot_topic_mapping_template.yaml`

| role | default_value | message_type | purpose | real_robot_confirmation_needed |
|---|---|---|---|---|
| `topics.scan` | `/scan` | `sensor_msgs/msg/LaserScan` | SLAM, costmaps, collision checking | LiDAR driver topic, frame_id, hz, min/max range |
| `topics.odom` | `/odom` | `nav_msgs/msg/Odometry` | Nav2 control and TF consistency | odom source, covariance, frame_id, child_frame_id |
| `topics.imu` | `/imu` | usually `sensor_msgs/msg/Imu` | optional EKF input | whether IMU exists and frame name |
| `topics.cmd_vel_input` | `/cmd_vel_nav` | `geometry_msgs/msg/Twist` | planned Nav2 command before mux/limiter | should not connect directly to base in dry-run |
| `topics.cmd_vel_output` | `/cmd_vel` | `geometry_msgs/msg/Twist` | physical base command topic | must stay locked until safety chain is verified |
| `topics.cmd_vel_mux_output` | `/cmd_vel` | `geometry_msgs/msg/Twist` | mux output to base | mux priority and timeout policy |
| `topics.tf` | `/tf` | `tf2_msgs/msg/TFMessage` | dynamic transforms | odom/base and map/odom availability |
| `topics.tf_static` | `/tf_static` | `tf2_msgs/msg/TFMessage` | static sensor/body transforms | base/laser and base/imu static transforms |
| `topics.map` | `/map` | `nav_msgs/msg/OccupancyGrid` | SLAM map for planning/explore | provided by SLAM Toolbox during mapping |
| `topics.map_updates` | `/map_updates` | implementation dependent | incremental map updates | optional, depends on SLAM/explore config |

## Dry-Run Policy

`dry_run.publish_cmd_vel` must remain `false`. P1 and P2 must not publish real `/cmd_vel`.

`dry_run.start_nav2`, `dry_run.start_slam`, and `dry_run.start_rviz` default to `false`. Sensor-only bringup should start only real drivers and TF publishers needed to inspect the interface.

## Active-Control Policy

`active_control.enabled_by_default` is `false`. Active control requires:

- `REAL_ROBOT_ACTIVE_CONTROL_CONFIRMED=YES`;
- verified hardware E-stop;
- verified cmd_vel mux;
- verified deadman switch;
- verified collision monitor;
- calibrated safety limits.
