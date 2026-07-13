# Adapter Real FAST-LIVO Validation

Result: `PASS_WITH_WARNINGS`.

Adapter input: P10 derived FAST-LIVO bag.

Adapter output bag: `/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping/derived_rosbags/rosbag2_v6_p10_adapter_outputs_v6_p10_20260710_212013`.

Output counts:
- `/bimodal/map_3d/local_registered`: 1704
- `/bimodal/map_3d/pointcloud`: 1
- `/ground/odom`: 1749
- `/odom`: 1749
- `/map`: 92
- `/ground/map_2d`: 92

Ground odom checks:
- invalid_count: 0
- timestamp_reverse_count: 0

Warning: global 3D adapter output `/bimodal/map_3d/pointcloud` has count 1 and is fallback/local-cloud based because `/Laser_map` was absent. Adapter real input consumption is proven; true FAST-LIVO cumulative `/Laser_map` adapter ingestion is not proven.
