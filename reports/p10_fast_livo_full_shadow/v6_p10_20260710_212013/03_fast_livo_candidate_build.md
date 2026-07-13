# FAST-LIVO Candidate Build

Selected route: `A1_CURRENT_LOCAL_FAST_LIVO_ROS2_LIO_ONLY_WITH_VALIDATION_DEP_COMPAT`.

Build result: `PASS_WITH_WARNINGS`.

Build sequence used:
`Livox-SDK2 -> livox_ros_driver2 -> sophus_compat -> g2o_compat -> vikit_common -> vikit_ros -> fast_livo`.

A2 reference implementation was attempted only as a network recovery path; clone failed due environment network restrictions, so A2 could not be evaluated.

FAST-LIVO source modifications:
- Added missing `<set>` include for build compatibility.
- Added LIO-only dummy pinhole camera initialization when `img_en=false`, because the codebase still constructs visual-manager internals even in LIO-only runtime. This does not enable visual fusion and does not replace LiDAR/IMU processing.

Not modified:
- IMU integration loop.
- LiDAR preprocessing and scan matching logic.
- Published odometry values.
- Nav2 planner or explore_lite algorithms.

Evidence:
- `logs/03_fast_livo_candidate_a1_build_retry4_lio_patch.log`
- `evidence/03_fast_livo_a1_build_status.env`
