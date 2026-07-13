# Bag Message Type Compatibility

status: PASS_FOR_LIVOX_INTERFACE

`livox_ros_driver2/msg/CustomMsg` was recovered and used to deserialize real `/livox/lidar` messages from the specified bag. Field layout matches expected `header`, `timebase`, `point_num`, `lidar_id`, `rsvd`, and `points[]` with `offset_time`, `x`, `y`, `z`, `reflectivity`, `tag`, `line`.
