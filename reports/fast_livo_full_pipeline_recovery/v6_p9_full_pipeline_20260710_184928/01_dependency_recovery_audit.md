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
