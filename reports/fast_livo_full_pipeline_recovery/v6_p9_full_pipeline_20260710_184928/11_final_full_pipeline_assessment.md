# 11 Final Full Pipeline Assessment

overall_result: PARTIAL_REAL_BAG_COMPATIBILITY_PIPELINE

## Answers

1. Livox interface recovered: YES, from local `GNSS_ROS2/src/livox_ros_driver2`.
2. FAST-LIVO source: recovered candidate from local `GNSS_ROS2/src/slam`, copied to `/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping/fast_livo_reprocess_ws/src/fast_livo`.
3. Config/extrinsic: `fast_livo/config/mid360.yaml`, `extrinsic_T=[0.04165,0.02326,-0.0284]`, `extrinsic_R=I`.
4. FAST-LIVO consumed LiDAR/IMU: NO, build blocked.
5. `/aft_mapped_to_init`: not generated.
6. `/cloud_registered`: not generated.
7. `/Laser_map`: not generated.
8. FAST-LIVO trajectory continuity: NOT_PROVEN.
9. Derived FAST-LIVO output bag: not created.
10. Adapter consumed FAST-LIVO output: NO.
11. Real 3D map: PARTIAL, route B generated a real-data voxel map from 100 Livox clouds and recorded pose.
12. ground odom: not published through V6 adapter; offline pose segment used.
13. valid 2D map: PARTIAL, sparse map with free_ratio=0.006007.
14. TF closure: not established live.
15. Nav2 multi-target planning success rate: not run, blocked by invalid sparse 2D map/TF.
16. explore_lite frontier/goal: insufficient evidence.
17. nonzero cmd_vel: 0.
18. route used: Route B compatibility backend after Route A build blocker.
19. Not proven: FAST-LIVO algorithm effectiveness, adapter full chain, Nav2 planner action, explore_lite shadow, real vehicle closed loop.
20. Next sensor-only stage: provide/build `vikit_common` and remaining FAST-LIVO dependencies, rerun FAST-LIVO, then validate adapter/map/TF/planner with no controller.

## Safety

- synthetic_source_used=NO
- gazebo_used=NO
- static_test_map_used=NO
- fake_odometry_used=NO
- real_vehicle_connected=NO
- real_vehicle_motion_test=NOT_RUN
- real_closed_loop_validation=NOT_RUN
- real_exploration_closed_loop=NOT_RUN
