# P2 Sensor-Only Bringup Checklist

Use this checklist before running `scripts/real_robot/p2_sensor_only_runtime_audit.sh`.

| item | status |
|---|---|
| Confirm robot is lifted, wheels free, or motor power disconnected | TODO |
| Confirm hardware E-stop is accessible | TODO |
| Confirm no autonomous navigation launch is running | TODO |
| Confirm no explore_lite process is running | TODO |
| Confirm no script will publish `/cmd_vel` or `/cmd_vel_nav` | TODO |
| Start LiDAR driver only | TODO |
| Start odom/base driver in read-only or motor-disabled mode | TODO |
| Start optional IMU driver if available | TODO |
| Start real `robot_state_publisher` or static TF publishers | TODO |
| Verify expected topic names match `config/real_robot/p2_sensor_only_topic_mapping.yaml` | TODO |
| Run `bash scripts/real_robot/p2_sensor_only_preflight.sh` | TODO |
| Run `bash scripts/real_robot/p2_sensor_only_runtime_audit.sh` | TODO |
| Save generated reports under `reports/real_robot/` | TODO |

Do not continue to P3 until the runtime audit says `ready_for_p3_tf_odom_slam_dry_run=YES`.
