# P10 Execution Plan

Stage: V6-P10-FAST_LIVO_DEPENDENCY_CLOSURE_AND_FULL_SHADOW.

Execution order followed:
1. Review P9 blocker and dependency evidence.
2. Recover/build dependency closure for current local FAST-LIVO source (Route A1).
3. Attempt reference-source recovery where network allowed; GitHub clone attempts were blocked by environment/network.
4. Run FAST-LIVO codebase in LiDAR-IMU-only mode using the specified raw rosbag.
5. Record derived FAST-LIVO output bag.
6. Validate V6 adapter against derived FAST-LIVO output.
7. Generate validation-only 2D projection from real FAST-LIVO odometry and registered cloud because `/Laser_map` was not published.
8. Run Nav2 planner-only and explore_lite shadow without controller or real vehicle connection.

Safety controls: no Gazebo, no synthetic pointcloud, no fake odometry, no static test map, no controller server, no BT navigator execution, no real vehicle connection.
