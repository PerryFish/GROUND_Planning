# FAST-LIVO Short Replay

Result: `PASS_WITH_WARNINGS`.

Short replay used raw `/livox/lidar` and `/livox/imu` from the specified rosbag with `--clock` and `use_sim_time=true`.

Observed output in short replay:
- `/aft_mapped_to_init`: 644 messages.
- `/cloud_registered`: 644 messages.
- `/tf`: 644 messages.
- `/map_status`: 134 messages.
- `/Laser_map`: 0 messages.

Warnings:
- `/Laser_map` was not published by this runtime path.
- LIO-only mode, not visual FAST-LIVO fusion.
- FastDDS logs contain sandbox-related interface/socket warnings, but replay and ROS graph communication completed.

Evidence:
- `logs/05_fast_livo_short_node.log`
- `evidence/05_short_output_bag_info.txt`
