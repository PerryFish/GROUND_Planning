# P7A1 Real Bag Interface Smoke Report

real_bag_smoke_test=NOT_RUN
bag_play_started=NOT_RUN
smoke_duration_sec=0
selected_input_mode=NOT_RUN
pointcloud_received=NOT_RUN
pose_or_odom_received=NOT_RUN
tf_lookup_success=NOT_RUN
points_map_frame=NOT_RUN
map_ingestion_ready=NOT_RUN
transform_success_count=0
transform_failure_count=0
dropped_cloud_count=0

Reason: no discovered bag is qualified for interface smoke under the requested policy. The best bag is partial and lacks `/tf`, `/tf_static`, raw sensor extrinsics, sufficient duration, and pointcloud rate. Also, the target project is read-only, so P7A1 adapters/config cannot be installed into 3DPlanner_FULL.

Offline rosbag2 sampling was completed and is recorded in `p7a1_message_type_and_frame_samples.md`; this is not claimed as a real-bag smoke PASS.
