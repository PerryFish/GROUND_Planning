# P7A1 Extrinsic Gap Report

sensor_extrinsic_available=NO
sensor_extrinsic_source=UNRESOLVED
static_extrinsic_invented=NO

Discovered bags do not include raw sensor topics or `/tf_static`. Therefore no LiDAR/camera/IMU extrinsic can be recovered from the bag.

Impact:

- Raw cloud transform validation is impossible.
- Raw `/livox/lidar` style mapping is blocked until static extrinsics are supplied by bag, URDF, calibration file, or explicit config.
- The current `/mapping/global_cloud` can be used as registered map-frame cloud only; this bypasses sensor extrinsic validation.

Required before P7B/live sensor and full P7A2 acceptance: provide real sensor frame, base frame, and calibrated static transform source.
