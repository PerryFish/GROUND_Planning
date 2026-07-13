# P7A1 TF Tree Inventory

bag_tf_present=NO
bag_tf_static_present=NO
tf_chain_complete=PARTIAL

All discovered bags lack `/tf` and `/tf_static`. Therefore no bag-native TF tree can be reconstructed.

Derived frame evidence from Odometry:

- `/state_estimation` type: `nav_msgs/msg/Odometry`
- `header.frame_id`: `map`
- `child_frame_id`: `base_link`
- possible derived dynamic TF if explicitly enabled: `map -> base_link`

Missing from bag:

- `map -> odom` or `odom -> base_link` decomposition
- sensor static extrinsics such as `base_link -> lidar_link`, `base_link -> camera_link`, `base_link -> imu_link`
- raw sensor frame ids because no raw sensor topics are present

TF adapter policy for these bags: a P7A1 adapter may publish dynamic `map -> base_link` from `/state_estimation` only when explicitly configured. It must not publish sensor extrinsics or static identity `map -> odom` by default.
