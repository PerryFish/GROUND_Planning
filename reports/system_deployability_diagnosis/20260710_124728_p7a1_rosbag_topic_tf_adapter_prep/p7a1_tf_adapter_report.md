# P7A1 TF Adapter Report

tf_adapter_required=YES
tf_adapter_ready=FAIL
duplicate_tf_guard=PASS_BY_DESIGN
static_map_odom_default_enabled=NO

Reason: selected bag has no `/tf` or `/tf_static`, but it does contain `/state_estimation` Odometry with `header.frame_id=map` and `child_frame_id=base_link`. A minimal adapter can publish dynamic `map -> base_link` from that Odometry only when explicitly enabled.

Policy:

1. Use bag `/tf` and `/tf_static` first when present.
2. If absent, publish dynamic TF from Odometry only when `allow_odom_to_tf_adapter=true`.
3. Publish dynamic TF from Pose only when `allow_pose_to_tf_adapter=true`.
4. Do not publish static `map->odom` identity unless `P7A1_ALLOW_STATIC_MAP_ODOM=1`.
5. Never publish zero sensor extrinsics.
6. Detect duplicate parent-child TF publishers before publishing.

Current target project is read-only, so this remains a report/template only.
