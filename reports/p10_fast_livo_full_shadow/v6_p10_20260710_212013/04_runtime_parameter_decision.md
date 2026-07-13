# Runtime Parameter Decision

Runtime mode: `FAST_LIVO_CODEBASE_LIO_ONLY`.

Reason:
- The raw bag contains `/livox/lidar` and `/livox/imu`.
- Image topic exists, but camera intrinsics, camera_info, synchronization, and LiDAR-camera extrinsics were not proven for this bag.
- Therefore P10 set `img_en=false`, `lidar_en=true`, `imu_en=true` for the first credible real replay.

Selected config: `validation_config/04_selected_mid360_lio_only.yaml`.

Preserved from recovered Mid-360 config:
- Livox topic contract.
- IMU topic contract.
- Mid-360 extrinsic values recovered in P9.

Limitations:
- Visual fusion effectiveness is `NOT_TESTED`.
- The recovered config is proven only for this offline replay, not for real-time vehicle deployment.
