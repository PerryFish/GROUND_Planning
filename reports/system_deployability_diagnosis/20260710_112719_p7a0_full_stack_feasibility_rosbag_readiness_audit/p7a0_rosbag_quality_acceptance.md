# P7A0 Rosbag Quality Acceptance

PointCloud2 checks: rate, point count, XYZ bounds, NaN/Inf ratio, timestamp monotonicity, frame_id stability, drop/jitter, raw vs registered classification, accumulated-map detection.

Odom/Pose checks: rate, position continuity, orientation continuity, jump count, covariance, child frame, total movement, stationary drift.

TF checks: chain availability, lookup success ratio, extrapolation failures, duplicate publisher detection, frame conflict detection.

Bag checks: duration, size, time ordering, `/clock`, loop playback suitability, and whether it covers unknown environment exploration.

Recommended minimum engineering thresholds:

- PointCloud2 >= 5 Hz, recommended >= 10 Hz.
- Odom/pose >= 10 Hz, recommended 20-50 Hz.
- TF query success >= 99%.
- Effective movement > 10 m.
- Duration >= 180 s.
- At least one turn and one stop.
- PointCloud2 `frame_id` non-empty.
- Sensor extrinsics available.

Current best candidate assessment:

- Duration about 11.65 s: FAIL for acceptance.
- PointCloud2 about 1.97 Hz: FAIL for recommended minimum.
- Odometry about 20.1 Hz: PASS.
- `/tf` and `/tf_static`: FAIL.
- Raw sensor chain: FAIL/unknown because `/mapping/global_cloud` is processed/global.
- Exploration coverage: FAIL; not enough time/motion/unknown region.
