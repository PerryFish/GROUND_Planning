# A1 Host Visual Env Gazebo Plugin Path Fix

Generated: 2026-06-30

modified_file=/home/nuaa/ZHY/Ground_Explore_v4/scripts/env_ground_explore_host_visual_v2.sh

## Changes

- Preserved real `HOME`, `DISPLAY`, `XAUTHORITY`, and `XDG_RUNTIME_DIR`.
- Kept A_DWA filtering.
- Kept FastDDS UDP-only disabled by default.
- Added explicit Gazebo ROS plugin path:
  - `GAZEBO_PLUGIN_PATH=/opt/ros/humble/lib:...`
- Added explicit ROS library path:
  - `LD_LIBRARY_PATH=/opt/ros/humble/lib:...`
- Added Gazebo resource path:
  - `GAZEBO_RESOURCE_PATH=/usr/share/gazebo-11:/opt/ros/humble/share:...`

gazebo_plugin_path_contains_ros_lib=PASS
ld_library_path_contains_ros_lib=PASS
fastdds_udp_only_enabled=NO
a_dwa_pollution_present=NO

root_cause=Stage A could run gzserver while failing to expose /gazebo and /spawn_entity; the environment now explicitly exposes Gazebo ROS plugin/library/resource paths.
