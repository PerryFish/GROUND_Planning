# P1 Host Final Environment

Generated: 2026-06-30T21:30:00+08:00

script=/home/nuaa/ZHY/Ground_Explore_v4/scripts/env_ground_explore_host_final.sh

## Properties

- Preserves real `HOME`, `DISPLAY`, `XAUTHORITY`, and `XDG_RUNTIME_DIR`.
- Clears underlay variables before sourcing ROS and the Ground_Explore_v4 workspace.
- Filters `/home/nuaa/ZHY/A_DWA` from ROS/Gazebo path variables.
- Uses ROS 2 Humble.
- Uses `TURTLEBOT3_MODEL=waffle`.
- Uses `ROS_DOMAIN_ID=58`.
- Uses `RMW_IMPLEMENTATION=rmw_fastrtps_cpp`.
- Does not enable FastDDS UDP-only XML by default.
- Does not set `ROS_LOCALHOST_ONLY` unless `GROUND_EXPLORE_FORCE_LOCALHOST=1`.
- Exposes Gazebo ROS plugin/library/resource paths explicitly.

host_final_env_script=PASS
a_dwa_filtered=PASS
fastdds_udp_only_default=DISABLED
