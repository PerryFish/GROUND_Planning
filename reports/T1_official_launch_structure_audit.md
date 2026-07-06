# T1 Official Launch Structure Audit

Generated: 2026-06-30

tb3_simulation_launch_exists=PASS
navigation_launch_exists=PASS
slam_launch_exists=PASS
waffle_model_exists=PASS
turtlebot3_urdf_or_xacro_exists=PASS

## Extracted Structure

`/opt/ros/humble/share/nav2_bringup/launch/tb3_simulation_launch.py` starts these pieces in one launch description:

- `gzserver -s libgazebo_ros_init.so -s libgazebo_ros_factory.so <world>`
- `gzclient` when `headless:=False`
- `robot_state_publisher` using `/opt/ros/humble/share/nav2_bringup/urdf/turtlebot3_waffle.urdf`
- `gazebo_ros spawn_entity.py` using `/opt/ros/humble/share/nav2_bringup/worlds/waffle.model`
- `bringup_launch.py`, which includes SLAM and Nav2 depending on launch arguments

## Staged Command Candidates

robot_state_publisher_command_candidate=ros2 launch /home/nuaa/ZHY/Ground_Explore_v4/launch/robot_state_publisher_tb3_waffle_v3.launch.py
spawn_entity_command_candidate=ros2 run gazebo_ros spawn_entity.py -entity turtlebot3_waffle -file /opt/ros/humble/share/nav2_bringup/worlds/waffle.model -x -2.0 -y -0.5 -z 0.01 -Y 0.0
slam_command_candidate=ros2 launch nav2_bringup slam_launch.py use_sim_time:=True params_file:=/opt/ros/humble/share/nav2_bringup/params/nav2_params.yaml
nav2_command_candidate=ros2 launch nav2_bringup navigation_launch.py use_sim_time:=True autostart:=True params_file:=/opt/ros/humble/share/nav2_bringup/params/nav2_params.yaml use_composition:=False

should_use_staged_bringup=YES

## Rationale

The all-in-one launch can activate Nav2 before Gazebo has published `/odom` and the odom/base TF chain. The staged command order prevents Nav2 lifecycle activation until `/scan`, `/odom`, `odom -> base_footprint`, `/map`, and `map -> odom` are valid.
