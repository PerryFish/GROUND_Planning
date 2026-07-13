# P7A0 Required TF And Frame Contract

Recommended full frame chain:

```text
map
  -> odom
    -> base_link
      -> lidar_link
      -> camera_link
      -> imu_link
```

Allowed shadow-only chain:

```text
odom
  -> base_link
    -> lidar_link
```

target_frame=odom_shadow
not_final_map_frame=YES when using odom-only shadow.

Checks required for every real bag:

1. PointCloud2 `header.frame_id` is non-empty and stable.
2. Odometry `header.frame_id` names parent frame.
3. Odometry `child_frame_id` names robot body frame.
4. `/tf` provides required dynamic parent-child chain.
5. `/tf_static` provides sensor extrinsics.
6. Message timestamps overlap and support lookup without extrapolation.
7. No duplicate conflicting TF publishers.
8. Frame aliases are normalized or explicitly remapped: `base_link/base_footprint`, `lidar_link/livox_frame`, `camera_link/camera_init`, `map/camera_init`, `odom/aft_mapped`.

Current discovered bags fail the full contract because they have no `/tf` and no `/tf_static`. Previous P7A shadow used project-side TF guard and direct map-frame cloud behavior, which is acceptable as a limited shadow test but not a complete real frame-chain validation.
