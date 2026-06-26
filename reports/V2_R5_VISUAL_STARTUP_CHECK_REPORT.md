# V2 R5 Visual Startup Check Report

- Generated: 2026-06-25T18:16:35+08:00
- Workspace: /home/nuaa/ZHY/Ground_Explore_v2
- ROS_DOMAIN_ID: 318
- GAZEBO_MASTER_URI: http://127.0.0.1:11510
- RMW_IMPLEMENTATION: rmw_fastrtps_cpp
- Startup-only mode: 1

## Checks

- Gazebo/Nav2/SLAM launch node evidence: NO
- RViz process started by wrapper: NO
- /map exists: NO
- /scan exists: NO
- /odom exists: NO
- /tf exists: NO
- /navigate_to_pose action exists: NO
- explore/frontier node evidence: NO
- robot visible in RViz: UNKNOWN
- obvious motion indication: UNKNOWN

## Notes

This is a short startup check only. No 300s, 600s, or coverage validation was performed. Human RViz observation is still required.

Startup failed before visualization because the restored environment used `rmw_fastrtps_cpp` and FastDDS rejected `ROS_DOMAIN_ID=318` with `Calculated port number is too high`. The Humble standard package `ros-humble-rmw-cyclonedds-cpp` is not installed, and sudo installation could not proceed because the session cannot provide an interactive password.

## Owned Processes

```
tb3_nav2_slam	2974784	2026-06-25T18:15:59+08:00
m_explore	2975078	2026-06-25T18:16:03+08:00
rviz	2975307	2026-06-25T18:16:08+08:00
```
