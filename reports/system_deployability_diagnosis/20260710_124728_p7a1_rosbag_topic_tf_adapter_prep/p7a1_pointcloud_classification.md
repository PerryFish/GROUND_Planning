# P7A1 PointCloud2 Classification

| Bag Topic | frame_id | Type | Classification | usable_for_realtime_mapping | usable_for_raw_transform_validation | usable_for_visual_comparison | Risk | Evidence |
|---|---|---|---|---|---|---|---|---|
| `/mapping/global_cloud` | `map` | `sensor_msgs/msg/PointCloud2` | REGISTERED_FRAME_CLOUD | PARTIAL | NO | YES | HIGH | 23 messages over ~11.6 s, each sample has width=437, fields x/y/z, frame_id=map |

The discovered PointCloud2 topic is already in `map` frame. It is not `/livox/lidar`, `/points_raw`, or another raw sensor stream. It can be used for direct map-frame ingestion smoke only. It cannot validate raw LiDAR frame, sensor-to-base extrinsic, deskewing, or raw transform chain.

No `/Laser_map` topic was found. No accumulated map cloud topic was found in the current visible bag set.
