# V6-P4-LOCALIZATION-VALIDATION

status: PARTIAL

## Source

The bag does not contain recorded FAST-LIVO native odometry `/aft_mapped_to_init`. It does contain `/localization/pose` as `geometry_msgs/msg/PoseStamped`, frame `camera_init`. V6 has no FAST-LIVO runtime package and no `livox_ros_driver2` interface package, so raw reprocess was blocked.

## Metrics

- message_count: 12060
- avg_rate_hz: 29.967
- timestamp_reverse_count: 0
- invalid_value_count: 0
- frame_id: `camera_init`
- frame_id_changes: 0
- total_path_length_m: 1421.282
- net_displacement_m: 22.961
- max_position_jump_m: 153.064
- max_yaw_jump_rad: 1.607

## Judgment

`/localization/pose` is continuous, finite, and frame-stable, but it has very large position jumps up to about 153 m and is not the V6 adapter's expected odometry type/topic. It is insufficient to prove FAST-LIVO localization validity for the V6 mapping chain.

## Evidence

- `04_localization_metrics.json`
- `04_localization_samples.csv`
- `04_localization_jump_events.csv`
- `04_localization_timestamp_gaps.csv`
