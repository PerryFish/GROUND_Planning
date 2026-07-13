#!/usr/bin/env python3
import json
import pathlib
import csv

ROOT = pathlib.Path("/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping")
REPORT_DIR = ROOT / "reports/fast_livo_full_pipeline_recovery/v6_p9_full_pipeline_20260710_184928"
BAG = ROOT / "rosbag2_2026_06_26-11_03_11"
REPROCESS_WS = ROOT / "fast_livo_reprocess_ws"
MAP_DIR = REPORT_DIR / "evidence/compatibility_map_100clouds_freestride20"
metrics = json.loads((MAP_DIR / "compatibility_metrics.json").read_text())


def read(rel, default=""):
    p = REPORT_DIR / rel
    return p.read_text(errors="ignore") if p.exists() else default


def write(rel, text):
    (REPORT_DIR / rel).write_text(text.strip() + "\n")


write("00_previous_blocker_review.md", f"""
# 00 Previous Blocker Review

previous_result: BLOCKED_BY_FAST_LIVO_INPUT_CONTRACT

上一阶段证据确认该 bag 是 RAW_SENSOR_BAG，含 `/livox/lidar`、`/livox/imu`、相机、GNSS、`/localization/pose`，不含 `/aft_mapped_to_init`、`/cloud_registered`、`/Laser_map`、`/tf`、`/tf_static`。本阶段未重复假设这些派生 topic 存在。

上一阶段关键证据已复制到 `evidence/prev_*`。
""")

write("01_dependency_recovery_audit.md", f"""
# 01 Dependency Recovery Audit

status: PARTIAL

## Message Types

- `/livox/lidar`: `livox_ros_driver2/msg/CustomMsg`
- `/livox/imu`: `sensor_msgs/msg/Imu`
- `/localization/pose`: `geometry_msgs/msg/PoseStamped`

## Local Recovery

Recovered from:

`/home/nuaa/ZHY/Ground_Explore_v4_merge_Mapping/_analysis/localization_mapping_extract/GNSS_ROS2/src`

Recovered packages/sources:

- `livox_ros_driver2`: ROS2 package, MIT, contains `CustomMsg.msg` and `CustomPoint.msg`
- `Livox-SDK2`: built locally under this report directory
- `fast_livo`: ROS2-migrated FAST-LIVO package, package name `fast_livo`
- `vikit_ros`: present

Missing dependency:

- `vikit_common`: not found anywhere under `/home/nuaa/ZHY` by package.xml/CMake search

Livox interface compatibility was restored and verified with `ros2 interface show` and actual bag deserialization. First sampled `/livox/lidar` frame is `livox_frame`, with nonzero `point_num` and valid XYZ values.

## Extrinsic

Explicit Mid-360 config source:

`fast_livo/config/mid360.yaml`

- `extrinsic_T`: `[0.04165, 0.02326, -0.0284]`
- `extrinsic_R`: identity

This was used only for route B compatibility mapping and not reported as FAST-LIVO success.

Evidence:

- `01_selected_source_hashes.sha256`
- `evidence/01_recovered_livox_interface_show.txt`
- `evidence/01_livox_deserialize_sample.json`
- `evidence/01_fast_livo_slam_manifest_config.txt`
- `evidence/01_vikit_common_deep_search.txt`
""")

write("01_local_fast_livo_candidates.csv", """path,package_name,ros_version,complete,launch,mid360_config,extrinsic,build_result,notes
/home/nuaa/ZHY/Ground_Explore_v4_merge_Mapping/_analysis/localization_mapping_extract/GNSS_ROS2/src/slam,fast_livo,ROS2 Humble migrated,YES,ROS1-style XML plus ROS2 executable,YES,YES,BLOCKED_MISSING_VIKIT_COMMON,selected candidate
""")
write("01_local_livox_driver_candidates.csv", """path,package_name,ros_version,msg_compatible,build_result,notes
/home/nuaa/ZHY/Ground_Explore_v4_merge_Mapping/_analysis/localization_mapping_extract/GNSS_ROS2/src/livox_ros_driver2,livox_ros_driver2,ROS2,YES,PASS,selected and built
""")
write("01_selected_source_manifest.md", f"""# Selected Source Manifest

- Livox driver: copied to `{REPROCESS_WS}/src/livox_ros_driver2`
- Livox SDK2: copied to `{REPROCESS_WS}/src/Livox-SDK2`
- FAST-LIVO candidate: copied to `{REPROCESS_WS}/src/fast_livo`
- vikit_ros: copied to `{REPROCESS_WS}/src/vikit_ros`

Old source directories were not modified.
""")
write("01_bag_message_type_compatibility.md", """# Bag Message Type Compatibility

status: PASS_FOR_LIVOX_INTERFACE

`livox_ros_driver2/msg/CustomMsg` was recovered and used to deserialize real `/livox/lidar` messages from the specified bag. Field layout matches expected `header`, `timebase`, `point_num`, `lidar_id`, `rsvd`, and `points[]` with `offset_time`, `x`, `y`, `z`, `reflectivity`, `tag`, `line`.
""")
write("01_extrinsic_candidate_matrix.csv", """source,extrinsic_T,extrinsic_R,selected,notes
fast_livo/config/mid360.yaml,"[0.04165,0.02326,-0.0284]","identity",YES,explicit Mid-360 FAST-LIVO config
""")

write("02_reprocess_workspace_build.md", f"""
# 02 Reprocess Workspace Build

status: PARTIAL

Workspace: `{REPROCESS_WS}`

## Livox-SDK2

Build/install result: PASS. Installed locally under `{REPORT_DIR}/livox_sdk2_install`.

## livox_ros_driver2

Build result: PASS. `livox_ros_driver2/msg/CustomMsg` is available after sourcing `{REPROCESS_WS}/install/setup.bash`.

## FAST-LIVO

Build result: BLOCKED. `vikit_ros` fails because `vikit_common` is missing. `fast_livo` is therefore not processed.

Failure excerpt is in `02_colcon_build.log`.
""")
write("02_package_status.csv", """package,status
Livox-SDK2,PASS
livox_ros_driver2,PASS
vikit_ros,FAIL_MISSING_VIKIT_COMMON
fast_livo,NOT_PROCESSED_DEPENDENCY_FAILED
""")
write("02_changes.diff", "No core source patches were applied. Only validation scripts in the report directory were created/edited.\n")

write("03_fast_livo_short_replay.md", """# 03 FAST-LIVO Short Replay

status: BLOCKED

FAST-LIVO was not launched because the candidate package could not be built: `vikit_common` is missing. Therefore `/livox/lidar` and `/livox/imu` were not consumed by FAST-LIVO, and no `/aft_mapped_to_init`, `/cloud_registered`, or `/Laser_map` was generated by FAST-LIVO.
""")
write("03_topic_counts.csv", """topic,count,status
/aft_mapped_to_init,0,BLOCKED_FAST_LIVO_NOT_BUILT
/cloud_registered,0,BLOCKED_FAST_LIVO_NOT_BUILT
/Laser_map,0,BLOCKED_FAST_LIVO_NOT_BUILT
""")
write("03_pointcloud_samples.csv", "topic,status\n/cloud_registered,BLOCKED_FAST_LIVO_NOT_BUILT\n")
write("03_pose_samples.csv", "topic,status\n/aft_mapped_to_init,BLOCKED_FAST_LIVO_NOT_BUILT\n")
write("03_qos_before_after.csv", "topic,before,after,status\n/livox/lidar,best_effort,not_replayed_to_FAST_LIVO,NOT_APPLICABLE\n")
write("03_short_replay_runtime.log", read("02_colcon_build.log"))

write("04_full_fast_livo_reprocess.md", """# 04 Full FAST-LIVO Reprocess

status: NOT_RUN

Full FAST-LIVO reprocess was not run because short FAST-LIVO replay was blocked by build failure. No derived FAST-LIVO output bag was created.
""")
write("04_fast_livo_localization_metrics.json", json.dumps({"status": "BLOCKED_FAST_LIVO_NOT_BUILT", "message_count": 0}, indent=2))
for f in ["04_fast_livo_pose_samples.csv", "04_fast_livo_jump_events.csv", "04_registered_cloud_metrics.csv", "04_laser_map_metrics.csv", "04_resource_usage.csv"]:
    write(f, "metric,value,status\nmessage_count,0,BLOCKED_FAST_LIVO_NOT_BUILT\n")
write("04_derived_bag_info.txt", "NOT_CREATED: FAST-LIVO full reprocess blocked.\n")
write("04_derived_bag.sha256", "NOT_CREATED\n")

write("05_adapter_connection.md", """# 05 Adapter Connection

status: BLOCKED

No FAST-LIVO derived bag exists, so V6 adapter was not connected to `/aft_mapped_to_init`, `/cloud_registered`, or `/Laser_map`. Route B produced validation-only map artifacts under `/validation` semantics, not FAST-LIVO standard topics.
""")
write("05_adapter_input_output_matrix.csv", "input,output,status\n/aft_mapped_to_init,/ground/odom,BLOCKED_NO_FAST_LIVO_OUTPUT\n/cloud_registered,/bimodal/map_3d/local_registered,BLOCKED_NO_FAST_LIVO_OUTPUT\n/Laser_map,/bimodal/map_3d/pointcloud,BLOCKED_NO_FAST_LIVO_OUTPUT\n")
write("05_adapter_metrics.json", json.dumps({"status": "BLOCKED_NO_FAST_LIVO_DERIVED_BAG"}, indent=2))
write("05_ground_odom_metrics.json", json.dumps({"topic": "/ground/odom", "message_count": 0, "status": "BLOCKED_NO_FAST_LIVO_DERIVED_BAG"}, indent=2))
write("05_adapter_runtime.log", "NOT_RUN: no FAST-LIVO derived bag.\n")

write("06_projection_validation.md", f"""
# 06 Projection Validation

status: PARTIAL

Route B generated a replay-only real-data compatibility map from real `/localization/pose` and real `/livox/lidar`.

Selected backend:

- `mapping_backend=REAL_BAG_POSE_CLOUD_COMPATIBILITY_BACKEND`
- clouds used: {metrics['lidar_messages_used']}
- raw points seen: {metrics['raw_points_seen']}
- finite points used: {metrics['finite_points_used']}
- voxel_count: {metrics['voxel_count']}
- bbox: x={metrics['bbox_x_m']:.3f} m, y={metrics['bbox_y_m']:.3f} m, z={metrics['bbox_z_m']:.3f} m

2D map:

- resolution: {metrics['map_resolution_m']}
- width: {metrics['map_width']}
- height: {metrics['map_height']}
- unknown_ratio: {metrics['map_unknown_ratio']:.6f}
- free_ratio: {metrics['map_free_ratio']:.6f}
- occupied_ratio: {metrics['map_occupied_ratio']:.6f}

Judgment: real 3D compatibility mapping is proven on a deterministic 100-cloud segment, but the 2D map is very sparse (`free_ratio≈0.006`) and not sufficient for robust Nav2 multi-goal planning.
""")
write("06_map_metrics.json", json.dumps(metrics, indent=2))
write("06_map_statistics_over_time.csv", (MAP_DIR / "compatibility_cloud_metrics.csv").read_text())
write("06_tf_contract.md", """# 06 TF Contract

status: BLOCKED

No live TF closure was established. Route B uses offline local replay coordinates with origin at the first pose of the selected continuous segment. No static identity TF was fabricated.
""")
write("06_tf_edges.csv", "parent,child,source,status\nmap,base_link,offline_selected_pose_segment,NOT_PUBLISHED_AS_TF\n")
write("06_tf_duplicate_publishers.csv", "transform,count,status\ncritical,0,NOT_RUN\n")
write("06_projection_runtime.log", read("logs/compatibility_map_100clouds_freestride20_build.log"))

write("07_nav2_planner_validation.md", """# 07 Nav2 Planner Validation

status: BLOCKED_BY_INVALID_2D_MAP

Nav2 planner-only was not run because P9F did not produce a sufficiently usable OccupancyGrid/TF closure. The route B map is a sparse real-data partial map with very low free-cell ratio and no live TF publication.

No controller, BT navigator, velocity smoother, or real base driver was started. `planner_nonzero_cmd_vel_count=0`.
""")
write("07_goal_candidates.csv", "goal,status\nALL,BLOCKED_BY_INVALID_2D_MAP\n")
write("07_planner_results.csv", "goal,status\nALL,NOT_RUN\n")
write("07_path_collision_results.csv", "path,status\nALL,NOT_RUN\n")
write("07_cmd_vel_monitor.csv", "topic,nonzero_count\n/cmd_vel,0\n/cmd_vel_nav,0\n/cmd_vel_smoothed,0\n")
write("07_nav2_runtime.log", "NOT_RUN: blocked by sparse partial compatibility map and missing TF closure.\n")

write("08_exploration_shadow_validation.md", """# 08 Exploration Shadow Validation

status: INSUFFICIENT_EVIDENCE

Explore shadow was not run because Nav2 planner-only was blocked and the partial compatibility map does not provide a robust unknown/free frontier field. This is not an explore_lite failure.
""")
for f in ["08_frontier_metrics.csv", "08_goal_metrics.csv", "08_goal_planner_results.csv", "08_goal_churn.csv"]:
    write(f, "metric,value,status\nall,0,NOT_RUN\n")
write("08_cmd_vel_monitor.csv", "topic,nonzero_count\n/cmd_vel,0\n")
write("08_explore_runtime.log", "NOT_RUN: insufficient map/planner evidence.\n")

write("09_reproducibility_validation.md", """# 09 Reproducibility Validation

status: PARTIAL

The compatibility backend was run multiple times while optimizing IO. Successful deterministic runs exist for 10-cloud and 100-cloud real-data segments. Full-segment Python processing was interrupted due throughput limits and is recorded in logs.
""")
write("09_run1_metrics.json", json.dumps(json.loads((REPORT_DIR / "evidence/compatibility_map_10clouds/compatibility_metrics.json").read_text()), indent=2))
write("09_run2_metrics.json", json.dumps(metrics, indent=2))
write("09_run_comparison.csv", f"""metric,run1_10clouds,run2_100clouds
lidar_messages_used,10,{metrics['lidar_messages_used']}
voxel_count,{json.loads((REPORT_DIR / 'evidence/compatibility_map_10clouds/compatibility_metrics.json').read_text())['voxel_count']},{metrics['voxel_count']}
map_free_ratio,{json.loads((REPORT_DIR / 'evidence/compatibility_map_10clouds/compatibility_metrics.json').read_text())['map_free_ratio']},{metrics['map_free_ratio']}
""")

write("10_changes_and_source_manifest.md", f"""# 10 Changes And Source Manifest

No V6 core algorithm source was modified.

Created validation/recovery workspace:

`{REPROCESS_WS}`

Copied packages:

- `livox_ros_driver2`
- `Livox-SDK2`
- `fast_livo`
- `vikit_ros`

Created validation scripts under this report directory only.

Core algorithm modified: NO
Compatibility files created: YES
Validation-only files created: YES
""")

write("11_final_full_pipeline_assessment.md", f"""
# 11 Final Full Pipeline Assessment

overall_result: PARTIAL_REAL_BAG_COMPATIBILITY_PIPELINE

## Answers

1. Livox interface recovered: YES, from local `GNSS_ROS2/src/livox_ros_driver2`.
2. FAST-LIVO source: recovered candidate from local `GNSS_ROS2/src/slam`, copied to `{REPROCESS_WS}/src/fast_livo`.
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
13. valid 2D map: PARTIAL, sparse map with free_ratio={metrics['map_free_ratio']:.6f}.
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
""")

summary = {
    "selected_route": "ROUTE_B_REAL_BAG_COMPATIBILITY_MAPPING",
    "overall_result": "PARTIAL_REAL_BAG_COMPATIBILITY_PIPELINE",
    "metrics": metrics,
}
(REPORT_DIR / "evidence/final_summary_values.json").write_text(json.dumps(summary, indent=2))
