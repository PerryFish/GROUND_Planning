# Final Algorithm Effectiveness Assessment

## Execution Summary

overall_result: BLOCKED_BY_FAST_LIVO_INPUT_CONTRACT

The specified real rosbag is readable and contains raw sensor data plus `/localization/pose`, but it does not contain the FAST-LIVO output topics required by the V6 adapter (`/aft_mapped_to_init`, `/cloud_registered`, `/Laser_map`). V6 also does not include a FAST-LIVO package or `livox_ros_driver2` interface needed to reprocess the raw Livox bag. Therefore the validation is blocked at the transition from raw bag to V6 mapping adapter.

## Stage Results

| stage | result |
|---|---|
| P0 environment/repo audit | PASS_WITH_WARNINGS |
| P1 rosbag audit | PASS_WITH_WARNINGS |
| P2 contract audit | PASS_WITH_WARNINGS |
| P3 build | PASS |
| P4 localization | PARTIAL |
| P5 3D mapping | BLOCKED |
| P5 adapter | BLOCKED |
| P5 ground odom | BLOCKED |
| P6 2D projection | BLOCKED |
| P6 TF closure | BLOCKED |
| P7 planner-only | BLOCKED |
| P8 explore shadow | BLOCKED |
| QoS | PASS_WITH_WARNINGS |
| Reproducibility | NOT_RUN |

## Direct Answers

1. rosbag complete/readable/time: YES, sqlite3, 412.361 s, 114603 messages, no timestamp reversals.
2. bag type: RAW_SENSOR_BAG. It has `/livox/lidar` and `/livox/imu`; it lacks recorded FAST-LIVO 3D/odom outputs.
3. FAST-LIVO localization output: native `/aft_mapped_to_init` absent. `/localization/pose` is continuous and finite but has large jumps and is not the V6 native odom input.
4. 3D pointcloud map: `/cloud_registered` and `/Laser_map` absent; no real 3D map can be proven.
5. adapter consumption: adapter contract is clear, but it cannot consume this bag because required topics are absent.
6. ground odom and 2D map: not produced from this bag.
7. TF closure: not closed; bag has no TF and bridge lacks native odom input.
8. Nav2 planner-only: not run because map/TF prerequisites failed.
9. explore_lite frontier/goal: not run because no valid real replay map/frontier exists.
10. offline replay proves bag readability and V6 package build/contract only; it does not prove mapping, planning, exploration, controller execution, or real vehicle closed loop.

## Safety

- synthetic_source_used=NO
- gazebo_used=NO
- real_vehicle_connected=NO
- real_vehicle_motion_test=NOT_RUN
- real_closed_loop_validation=NOT_RUN
- real_exploration_closed_loop=NOT_RUN
- git_push_performed=NO
- files_deleted=NO

## Main Blockers

- Missing `livox_ros_driver2` type support prevents raw `/livox/lidar` replay/reprocess.
- V6 contains no FAST-LIVO runtime package/launch.
- The bag lacks recorded FAST-LIVO outputs `/aft_mapped_to_init`, `/cloud_registered`, `/Laser_map`.
- Current execution sandbox restricts ROS graph socket/DDS introspection; this is secondary to the input-contract blocker.

## Next Minimal Fix

Provide either:

1. a FAST-LIVO output bag containing `/aft_mapped_to_init`, `/cloud_registered`, `/Laser_map` with matching frames and QoS, or
2. the V6 FAST-LIVO and `livox_ros_driver2` packages/config/extrinsics required to reprocess `/livox/lidar` and `/livox/imu`.

Then rerun P4-P8 with the same validation scripts and no synthetic sources.

## Evidence Index

See CSV/JSON/log files in this report directory, especially `01_topic_inventory.csv`, `04_localization_metrics.json`, `05_pointcloud_topic_metrics.csv`, `06_map_statistics.json`, and `logs/readonly_adapter_launch.log`.
