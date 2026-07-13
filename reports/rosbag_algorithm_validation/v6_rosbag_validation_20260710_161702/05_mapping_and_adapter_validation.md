# V6-P5-REAL-ROSBAG-MAPPING-ADAPTER

status: BLOCKED

## FAST-LIVO 3D Outputs

- `/cloud_registered`: absent from bag
- `/Laser_map`: absent from bag
- `/aft_mapped_to_init`: absent from bag
- V6 FAST-LIVO runtime: not found
- `livox_ros_driver2` interface: not installed

## Adapter Runtime Probe

The readonly adapter launch started and logged its contract. It subscribes to `/cloud_registered`, `/Laser_map`, `/aft_mapped_to_init`, `/path`, `/map_status`, and `/planning/esdf_map`. The selected bag provides none of the required cloud/odom topics, so adapter output cannot be produced from real data.

Full bag play warning:

```text
stdin is not a terminal device. Keyboard handling disabled.getifaddrs: Operation not permitted
getifaddrs: Operation not permitted
getifaddrs: Operation not permitted
getifaddrs: Operation not permitted
[37;1m2026-07-10 16:41:37.990 [31;1m[[37;1mTRANSPORT[31;1m Error] [37mAll whitelist interfaces were filtered out[34;1m -> Function [36mUDPv4Transport[m
[37;1m2026-07-10 16:41:37.990 [31;1m[[37;1mTRANSPORT_UDP[31;1m Error] [37mError creating socket: Operation not permitted[34;1m -> Function [36minit[m
[37;1m2026-07-10 16:41:37.990 [31;1m[[37;1mRTPS_PARTICIPANT[31;1m Error] [37mUser transport failed to register.[34;1m -> Function [36mRTPSParticipantImpl[m
[INFO] [1783672897.998819029] [rosbag2_storage]: Opened database '/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping/rosbag2_2026_06_26-11_03_11/rosbag2_2026_06_26-11_03_11_0.db3' for READ_ONLY.
[INFO] [1783672897.998868142] [rosbag2_player]: Set rate to 1
[WARN] [1783672898.135575374] [rosbag2_player]: Ignoring a topic '/livox/lidar', reason: package 'livox_ros_driver2' not found, searching: [/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping/reports/rosbag_algorithm_validation/v6_rosbag_validation_20260710_161702/colcon_install/merge_mapping_bringup, /home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping/reports/rosbag_algorithm_validation/v6_rosbag_validation_20260710_161702/colcon_install/p4_nav2_shadow_clients, /home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping/reports/rosbag_algorithm_validation/v6_rosbag_validation_20260710_161702/colcon_install/p3_nav2_action_shadow, /home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping/reports/rosbag_algorithm_validation/v6_rosbag_validation_20260710_161702/colcon_install/p2_synthetic_fast_livo_source, /home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping/reports/rosbag_algorithm_validation/v6_rosbag_validation_20260710_161702/colcon_install/localization_status_monitor, /home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping/reports/rosbag_algorithm_validation/v6_rosbag_validation_20260710_1617
```

## Judgment

The current adapter can consume FAST-LIVO output topics by contract, but this specific bag does not contain those outputs and V6 cannot reprocess raw Livox data in the current environment. No synthetic pointcloud or fake odometry was used.

## Evidence

- `05_pointcloud_topic_metrics.csv`
- `05_ground_odom_metrics.json`
- `logs/readonly_adapter_launch.log`
- `logs/full_bag_play_probe.log`
