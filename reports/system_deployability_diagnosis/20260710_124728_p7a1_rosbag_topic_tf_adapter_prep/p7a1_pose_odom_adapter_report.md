# P7A1 Pose/Odometry Adapter Report

pose_odom_adapter_required=NO for selected bag
pose_odom_adapter_ready=NOT_REQUIRED
adapter_node_created=NO
reason=Selected bag already contains `/state_estimation` as `nav_msgs/msg/Odometry` with `header.frame_id=map` and `child_frame_id=base_link`.

Design for future Pose-only bags:

- Node name: `p7a_pose_to_odom_adapter_node`.
- Inputs: PoseStamped or PoseWithCovarianceStamped.
- Outputs: `/bimodal/real/odom` and `/bimodal/real/interface_status`.
- Preserve source timestamp and frame.
- Preserve covariance when present.
- Do not fabricate precise twist; unknown velocity should be zero with status warning or omitted semantics.
- Status must include `localization_source=EXTERNAL_POSE_ADAPTER`.
- Parent and child frames must be explicit parameters.
- TF publication disabled by default.

No code was written because the target project is read-only in this sandbox.
