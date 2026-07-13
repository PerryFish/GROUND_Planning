# QoS Compatibility Audit

status: PASS_WITH_WARNINGS

## Bag QoS

- `/livox/lidar`, `/livox/imu`, `/usb_cam/left/image_raw`, `/localization/pose`: metadata reliability value `1` (best effort in ROS 2 enum terms).
- GNSS topics: metadata reliability value `2` (reliable in ROS 2 enum terms).
- No `/tf`, `/tf_static`, `/map`, `/odom`, `/cloud_registered`, `/Laser_map`, `/aft_mapped_to_init` QoS exists in bag metadata because those topics are absent.

## Runtime

No QoS override was applied. The blocker is topic/type absence plus missing Livox interface, not a demonstrated QoS mismatch. If a future FAST-LIVO output bag is used, sensor-data QoS should be checked for PointCloud2 and transient local durability for map if applicable.

qos_override_required=NO
