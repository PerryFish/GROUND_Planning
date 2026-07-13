# Jetson Nano Validation Checklist

## 1. Power-On Checklist

- [ ] Robot wheels lifted or motor power disabled for first tests.
- [ ] Hardware emergency stop physically reachable.
- [ ] Battery voltage safe.
- [ ] Jetson power supply stable and separate from noisy motor supply.
- [ ] Common ground strategy reviewed.
- [ ] Test area clear.

## 2. Jetson System Checklist

- [ ] `uname -a` captured.
- [ ] `lsb_release -a` captured.
- [ ] `/etc/nv_tegra_release` captured.
- [ ] `df -h` has enough free space.
- [ ] `free -h` has enough memory/swap.
- [ ] `tegrastats` checked under load.
- [ ] USB/camera/base devices visible.

## 3. ROS2 Humble Checklist

- [ ] `ROS_DISTRO=humble`.
- [ ] `ros2 --version` works.
- [ ] `colcon` available.
- [ ] `rosdep` available.
- [ ] Workspace can be built without editing `/opt/ros/humble`.

## 4. Network Checklist

- [ ] Fixed IP or known DHCP reservation.
- [ ] Host can ping Jetson.
- [ ] Jetson can ping host.
- [ ] SSH works.
- [ ] `ROS_DOMAIN_ID` matches.
- [ ] RMW is compatible.
- [ ] `ROS_LOCALHOST_ONLY` is not blocking multi-machine DDS.
- [ ] Time sync works.

## 5. Sensor Checklist

- [ ] `/scan` exists.
- [ ] `/scan` type is `sensor_msgs/msg/LaserScan`.
- [ ] `/scan` rate >=5Hz, preferred >=10Hz.
- [ ] LiDAR `frame_id` matches TF.
- [ ] Stereo image topics exist if camera is used.
- [ ] Camera info topics exist.
- [ ] Depth/pointcloud topics tested only if needed.

## 6. TF Checklist

- [ ] `map -> odom` available when SLAM/localization runs.
- [ ] `odom -> base_link` or `odom -> base_footprint` available.
- [ ] Base-to-laser static TF correct.
- [ ] Base-to-camera static TF correct.
- [ ] Base-to-IMU static TF correct if IMU exists.
- [ ] No duplicate conflicting TF publishers.

## 7. Odom Checklist

- [ ] `/odom` exists.
- [ ] `/odom` type is `nav_msgs/msg/Odometry`.
- [ ] Rate >=20Hz preferred.
- [ ] `child_frame_id` is correct.
- [ ] Stationary robot does not drift excessively.
- [ ] Wheel direction and angular sign are correct.

## 8. SLAM Checklist

- [ ] `use_sim_time=false`.
- [ ] SLAM receives `/scan`.
- [ ] SLAM receives TF and odom.
- [ ] `/map` publishes.
- [ ] Map does not rotate or jump unexpectedly.

## 9. Nav2 Checklist

- [ ] Real footprint measured and configured.
- [ ] Speed and acceleration limits conservative.
- [ ] Costmap obstacle source uses real `/scan`.
- [ ] Inflation radius conservative.
- [ ] Nav2 output is `/cmd_vel_nav` or otherwise isolated.
- [ ] Raw Nav2 output cannot directly reach motors.

## 10. Safety Checklist

- [ ] Hardware estop tested.
- [ ] Software estop tested.
- [ ] Deadman tested.
- [ ] cmd_vel mux tested.
- [ ] Collision monitor or near-distance stop tested.
- [ ] Base driver command timeout tested.
- [ ] Low battery behavior defined.

## 11. First Motion Checklist

- [ ] Wheels raised.
- [ ] Max linear speed <=0.05 m/s.
- [ ] Max angular speed <=0.2 rad/s.
- [ ] Zero command stops wheels.
- [ ] Estop stops wheels.
- [ ] Communication loss stops wheels.

## 12. Exploration Checklist

- [ ] Small controlled area.
- [ ] Low speed only.
- [ ] Operator at estop.
- [ ] explore_lite output goes through Nav2 and safety chain.
- [ ] Return home tested separately before full exploration.

## 13. Data Recording Checklist

- [ ] Save system info.
- [ ] Save ROS graph info.
- [ ] Save TF graph.
- [ ] Save SLAM/Nav2 logs.
- [ ] Save selected bag only if storage and CPU allow.
- [ ] Save command-chain topics: `/cmd_vel_nav`, `/cmd_vel_safe`, final base command topic.

