# Full FAST-LIVO Reprocess

Result: `PASS_WITH_WARNINGS`.

Derived output bag: `/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping/derived_rosbags/rosbag2_v6_fast_livo_p10_v6_p10_20260710_212013`.

Derived bag counts:
- `/aft_mapped_to_init`: 4119
- `/cloud_registered`: 4119
- `/path`: 4119
- `/tf`: 4119
- `/map_status`: 426
- `/Laser_map`: 0

Localization metrics:
- rate_hz: 9.99970528094204
- invalid_count: 0
- timestamp_reverse_count: 0
- max_position_jump_m: 0.1506940945986597
- total_path_length_m: 64.52993159317874

Registered cloud metrics:
- count: 4119
- nonempty_ratio: 1.0
- sampled_median_points: 9574.5
- sampled_bbox_xyz: [-64.26703643798828, -74.97506713867188, -57.2175178527832, 46.186065673828125, 70.000244140625, 67.34944915771484]

Warnings:
- `/Laser_map` count is zero; cumulative map publication by FAST-LIVO is not proven.
- Registered cloud sampled Z range is large; 2D projection therefore used relative-height filtering and ray tracing, and retained this as a warning.

Evidence:
- `evidence/06_derived_bag_info.txt`
- `evidence/06_fast_livo_metrics.json`
- `evidence/06_derived_bag.sha256`
