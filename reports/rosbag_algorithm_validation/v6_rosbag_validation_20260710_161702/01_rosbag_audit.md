# V6-P1-ROSBAG-AUDIT

status: PASS_WITH_WARNINGS

## Bag

- path: `/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping/rosbag2_2026_06_26-11_03_11`
- readable: YES
- storage_id: sqlite3
- duration_sec: 412.361266549
- total_message_count: 114603
- size: 27.6 GiB
- start: Jun 26 2026 11:03:12.162757363
- end: Jun 26 2026 11:10:04.524023912

## Topic Inventory

| topic | type | count | avg_hz | timestamp_reverse_count |
|---|---:|---:|---:|---:|
| /livox/imu | sensor_msgs/msg/Imu | 82474 | 200.00181076706343 | 0 |
| /livox/lidar | livox_ros_driver2/msg/CustomMsg | 4123 | 10.000161257573685 | 0 |
| /localization/pose | geometry_msgs/msg/PoseStamped | 12060 | 29.966593780299444 | 0 |
| /mavros/global_position/raw/fix | sensor_msgs/msg/NavSatFix | 1965 | 4.77204472226364 | 0 |
| /mavros/global_position/raw/gps_vel | geometry_msgs/msg/TwistStamped | 1941 | 4.715944095945831 | 0 |
| /mavros/global_position/raw/satellites | std_msgs/msg/UInt32 | 1929 | 4.686773271641632 | 0 |
| /usb_cam/left/image_raw | sensor_msgs/msg/Image | 10111 | 24.63463671352412 | 0 |

## Classification

```text
bag_classification=RAW_SENSOR_BAG
primary_validation_mode=raw_reprocess_required_from_bag_contents
raw_reprocess_required=YES
recorded_fast_livo_output_available=NO

```

Reason: the bag contains `/livox/lidar` and `/livox/imu`, but does not contain `/aft_mapped_to_init`, `/cloud_registered`, `/Laser_map`, `/tf`, `/tf_static`, `/odom`, `/path`, or `/map_status`.

`/localization/pose` is present as `geometry_msgs/msg/PoseStamped`, frame `camera_init`, but it is not the adapter's configured native odometry input.

## Warnings

- `livox_ros_driver2/msg/CustomMsg` is recorded but the package is not installed, so full raw replay logs warn that `/livox/lidar` is ignored.
- No timestamp reversals were found.
- `/localization/pose` has 316 gaps over 5x median period; see P4.

## Evidence

- `01_rosbag_info.txt`
- `01_metadata_original.yaml`
- `01_bag_files.sha256`
- `01_topic_inventory.csv`
- `01_topic_rate_and_gap_statistics.csv`
- `01_message_samples.csv`
- `01_frame_id_samples.csv`
