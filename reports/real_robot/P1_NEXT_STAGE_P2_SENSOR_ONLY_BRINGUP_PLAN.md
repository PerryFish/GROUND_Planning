# P1 Next Stage: P2 Sensor-Only Bringup Plan

## Goal

P2 starts only real sensors, base-state publishing, robot description, and TF. The robot must not move.

## Non-Negotiable Constraints

- Do not start Gazebo.
- Do not start RViz unless separately approved for visualization.
- Do not start Nav2 active control.
- Do not start explore_lite.
- Do not publish `/cmd_vel`.
- Keep motor output disabled, robot lifted, or base command path disconnected.

## P2 Steps

| step | action | expected_result |
|---|---|---|
| 1 | Start real base driver in odom-only or motor-disabled mode | `/odom` publishes, no motion |
| 2 | Start LiDAR driver | `/scan` publishes LaserScan |
| 3 | Start optional IMU driver | `/imu` publishes if available |
| 4 | Start real robot_state_publisher/static TF | `/tf_static` has sensor frames |
| 5 | Run topic audit | `P1_REAL_ROBOT_TOPIC_AUDIT_RUNTIME.md` shows required topics |
| 6 | Run TF audit | `P1_REAL_ROBOT_TF_AUDIT_RUNTIME.md/json` shows odom/base and base/laser |
| 7 | Record rosbag2 | `/scan`, `/odom`, `/tf`, `/tf_static`, optional `/imu` captured |
| 8 | Review frame_id fields | scan and odom frame names match TF tree |

## Draft Commands

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4
ros2 launch <real_robot_pkg> <sensor_only_or_motor_disabled.launch.py>
bash scripts/real_robot/audit_real_robot_topics_p1.sh
python3 scripts/real_robot/audit_real_robot_tf_p1.py
ros2 bag record /scan /odom /tf /tf_static /imu
```

The launch command is a placeholder until the user provides the real base and sensor driver package names.

## P2 Acceptance Criteria

- `/scan` exists, type is `sensor_msgs/msg/LaserScan`, hz is stable;
- `/odom` exists, type is `nav_msgs/msg/Odometry`, hz is stable;
- `/tf` and `/tf_static` exist;
- `odom->base_link` or `odom->base_footprint` is valid;
- `base_link/base_footprint->laser` is valid;
- frame_id values match the TF tree;
- rosbag2 captures core topics;
- no real `/cmd_vel` is published;
- robot remains stationary.
