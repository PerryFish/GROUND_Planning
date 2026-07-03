# Ground Explore V4 E2 Env Source and Path Fix

Generated: 2026-06-29T16:44:00+08:00

## Result

env_ground_explore_updated=PASS
install_setup_source_guard=PASS
ros_localhost_only_set=PASS
clean_gazebo_model_path_mode=PASS
gazebo_model_path_polluted=YES
explore_lite_pkg_visible_after_env=PASS
explore_lite_launch_visible_after_env=PASS

## Changes

- `scripts/env_ground_explore.sh` now sources `/opt/ros/humble/setup.bash`.
- It sources `/home/nuaa/ZHY/Ground_Explore_v4/ros2_ws/install/setup.bash` only when the file is readable.
- It exports `TURTLEBOT3_MODEL=waffle`, `ROS_DOMAIN_ID=58`, `RMW_IMPLEMENTATION=rmw_fastrtps_cpp`, and `ROS_LOCALHOST_ONLY=1`.
- It reports `gazebo_model_path_polluted=YES` when old A_DWA paths are present in the inherited environment.
- It supports `GROUND_EXPLORE_CLEAN_GAZEBO_PATH=1`, which forces:

```text
/opt/ros/humble/share/turtlebot3_gazebo/models:/opt/ros/humble/share/turtlebot3_simulations/turtlebot3_gazebo/models:/usr/share/gazebo-11/models
```

## Verification

```text
ros2 pkg prefix explore_lite -> /home/nuaa/ZHY/Ground_Explore_v4/ros2_ws/install/explore_lite
ros2 launch explore_lite explore.launch.py --show-args -> PASS
```

The inherited `AMENT_PREFIX_PATH` still includes `/home/nuaa/ZHY/A_DWA/...` after sourcing ROS overlays, but run scripts now force a clean Gazebo model path before launch.
