# P7A0 Rosbag Requirements

## A. Minimum Runnable Bag

Required:

1. One 3D `sensor_msgs/msg/PointCloud2` topic.
2. One pose source: `nav_msgs/msg/Odometry`, `geometry_msgs/msg/PoseStamped`, `geometry_msgs/msg/PoseWithCovarianceStamped`, or recoverable TF.
3. Static sensor extrinsic from sensor frame to `base_link`/`base_footprint`.
4. Dynamic `base_link` to `odom` or `map` pose.
5. Valid, monotonic timestamps.
6. Sufficient duration and motion to cause map growth.

## B. Recommended Complete Bag

Recommended topics: raw LiDAR PointCloud2, registered PointCloud2 as reference, `/tf`, `/tf_static`, `/odom`, localization pose, IMU, camera image, camera info, mode commands, diagnostics, `/clock` or clear time sync information.

## C. Ideal Acceptance Bag

Ideal bag contains multi-directional motion, straight segments, turns, stops, open areas, narrow areas, obstacles, height variation, at least one revisit, duration 3-10 minutes, low drop rate, explicit frame ids, stable odom/TF, and ground truth or human reference notes.

Suggested engineering thresholds, not theoretical limits:

- PointCloud2 >= 5 Hz, recommended >= 10 Hz.
- Odom/pose >= 10 Hz, recommended 20-50 Hz.
- TF lookup success >= 99%.
- Effective movement > 10 m.
- Duration >= 180 s.
- PointCloud2 `header.frame_id` must not be empty.
- Static sensor extrinsic must be available.
