# Real Robot Deployment Gap List V1

| category | gap | current_status | risk_level | required_action | recommended_file_or_module | priority |
|---|---|---|---|---|---|---|
| hardware | Real chassis model is not specified | UNKNOWN | HIGH | Select and document chassis kinematics, dimensions, payload, motor limits | `reports/` hardware checklist | P0 |
| hardware | Motor controller interface not defined | MISSING | HIGH | Add ROS2 base driver or bridge with command timeout | real bringup package | P0 |
| hardware | Wheel encoder availability not confirmed | UNKNOWN | HIGH | Confirm encoder topic and covariance | base driver, EKF config | P0 |
| hardware | LiDAR model/topic/frame not defined | MISSING | HIGH | Add sensor driver and topic remap | real sensor launch | P0 |
| hardware | IMU availability not confirmed | UNKNOWN | MEDIUM | Add IMU driver if used for odom fusion | `robot_localization` config | P1 |
| hardware | Compute platform not specified | UNKNOWN | MEDIUM | Define NUC/Jetson/laptop CPU, RAM, network, GPU/display mode | deployment README | P1 |
| hardware | Hardware emergency stop not integrated | MISSING | CRITICAL | Add physical E-stop that cuts motor power or disables drive | base controller wiring | P0 |
| hardware | Power/battery monitoring missing | MISSING | MEDIUM | Publish battery state and add low-voltage stop policy | hardware status node | P2 |
| hardware | Network mode not defined | UNKNOWN | MEDIUM | Define wired/Wi-Fi, ROS_DOMAIN_ID, multicast/DDS settings | real env profile | P1 |
| software | Real base ROS2 driver missing | MISSING | CRITICAL | Install/create driver that publishes odom and subscribes safe cmd topic | `launch/real_robot_bringup.launch.py` | P0 |
| software | Sensor driver missing | MISSING | HIGH | Add LiDAR and optional IMU launch | `launch/real_sensors.launch.py` | P0 |
| software | Real URDF/xacro missing | MISSING | HIGH | Create robot description with measured frames | `description/` or real robot package | P0 |
| software | Static TF for LiDAR not defined | MISSING | HIGH | Publish `base_link/base_footprint -> laser` transform | real TF launch | P0 |
| software | EKF not configured | MISSING | HIGH | Fuse wheel odom and IMU if available | `config/real_ekf.yaml` | P1 |
| software | `cmd_vel_mux`/`twist_mux` missing | MISSING | CRITICAL | Gate Nav2, teleop, E-stop, and watchdog channels | `config/real_twist_mux.yaml` | P0 |
| software | Collision monitor not configured | MISSING | CRITICAL | Add near-obstacle stop/slow zones | `config/real_collision_monitor.yaml` | P0 |
| software | Real robot launch missing | MISSING | HIGH | Separate sim launch from real launch | `launch/real_robot_explore.launch.py` | P0 |
| software | Real robot params missing | MISSING | HIGH | Split sim, real dry-run, and real active profiles | `config/nav2_real_*.yaml` | P0 |
| software | rosbag2 recording policy missing | MISSING | MEDIUM | Record core topics for every run | `scripts/record_real_robot_bag_v1.sh` | P2 |
| software | Dry-run auditor missing | CREATED_IN_THIS_AUDIT | LOW | Use before real active tests | `scripts/audit_real_robot_readiness_v1.sh` | P1 |
| parameters | Footprint not measured | MISSING | HIGH | Replace `robot_radius: 0.22` with footprint or measured radius | `config/nav2_real_active.yaml` | P0 |
| parameters | Wheelbase/kinematics not defined | MISSING | HIGH | Document differential/Ackermann/omni model and limits | base driver config | P0 |
| parameters | Max velocity not calibrated | SIM_DEFAULT | HIGH | Start with conservative real limits, then tune | Nav2 controller and smoother params | P0 |
| parameters | Max acceleration not calibrated | SIM_DEFAULT | HIGH | Limit acceleration/deceleration for traction and safety | Nav2 DWB/smoother/base driver | P0 |
| parameters | Obstacle/raytrace ranges are TB3-style | SIM_DEFAULT | MEDIUM | Match real LiDAR min/max and environment | costmap obstacle layer | P1 |
| parameters | Inflation radius not validated | SIM_DEFAULT | HIGH | Set from footprint, localization uncertainty, stopping distance | costmap inflation layer | P0 |
| parameters | SLAM parameters use sim time | SIM_DEFAULT | HIGH | Set `use_sim_time=false`, real scan frame, range, queue/tolerance | SLAM real params | P0 |
| parameters | Return-home tolerance not safety reviewed | SIM_DEFAULT | MEDIUM | Define home zone, cancel rules, and obstacle constraints | return home profile | P2 |
| validation | No-motion dry run not performed | MISSING | HIGH | Validate graph without motor output | dry-run auditor and remapped cmd topic | P1 |
| validation | Sensor-only bringup not validated | MISSING | HIGH | Check scan hz, odom hz, TF static/dynamic | real sensor logs | P1 |
| validation | TF validation not performed | MISSING | HIGH | Verify map/odom/base/laser chain | `tf2_echo`, `view_frames` | P1 |
| validation | Odom validation not performed | MISSING | HIGH | Compare measured displacement and rotation | odom test report | P2 |
| validation | SLAM validation not performed | MISSING | MEDIUM | Build small map at low speed | SLAM bag/report | P3 |
| validation | Manual goal low-speed test missing | MISSING | HIGH | Run short goals under E-stop supervision | Nav2 manual goal report | P5 |
| validation | Exploration low-speed test missing | MISSING | HIGH | Run bounded exploration area | explore report and rosbag2 | P6 |
| validation | Emergency stop validation missing | MISSING | CRITICAL | Test hardware and software stop paths | E-stop validation report | P0 |
| validation | Return-home real validation missing | MISSING | HIGH | Test after manual-goal safety is proven | return home report | P7 |
