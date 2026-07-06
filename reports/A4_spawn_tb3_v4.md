# A4 Spawn TB3 v4

Generated: 2026-06-30T16:55:00+08:00

status=NOT_RUN

## Reason

`probe_spawn_tb3_v4.sh` was intentionally not executed because Stage A did not expose `/spawn_entity` in the current validation run.

## Gate Status

gazebo_node=FAIL
spawn_entity_service=FAIL
clock_topic=FAIL
robot_state_publisher=NOT_RUN
robot_description_topic=NOT_RUN
tf_static_topic=NOT_RUN
spawn_request_sent=NOT_RUN
spawn_success=NOT_RUN
turtlebot3_diff_drive=NOT_RUN
turtlebot3_laserscan=NOT_RUN
joint_states_topic=NOT_RUN
scan_topic=NOT_RUN
odom_topic=NOT_RUN
cmd_vel_subscriber=NOT_RUN
tf_odom_base_footprint=NOT_RUN
tf_base_footprint_base_link=NOT_RUN
spawn_tb3_v4=NOT_RUN

root_cause=Stage C is blocked until Gazebo ROS factory exposes /gazebo, /spawn_entity, and /clock.

## Next Gate

Run Stage A factory validation in the host Ubuntu GUI terminal:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4
bash scripts/probe_gazebo_ros_factory_v4.sh
cat test-log/latest/gazebo_factory_probe_v4_summary.md
```
