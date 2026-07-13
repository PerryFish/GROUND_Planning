# P7A0 Localization Feasibility Audit

Current project does not contain an integrated localization algorithm. It consumes or fabricates pose through `nav_msgs/Odometry`, `/tf`, `/tf_static`, and the fake executor/visual TF guard.

| Check | Result | Evidence |
|---|---|---|
| LiDAR odometry | NO | no LIO node/package; no scan matching backend |
| visual odometry | NO | camera/depth is synthetic visualization only |
| LiDAR-inertial odometry | NO | no IMU integration or factor graph |
| GNSS localization | NO | no GPS/GNSS topic consumer or fusion |
| IMU integration | NO | no `sensor_msgs/Imu` integration path |
| scan matching | NO | no ICP/NDT/LOAM-style matcher |
| loop closure | NO | no pose graph or loop closure component |
| relocalization | NO | no lost-localization recovery |
| map->odom dynamic estimation | NO | visual TF guard publishes identity static map->odom, not estimated |
| odom->base_link dynamic estimation | PARTIAL/EXTERNAL | fake executor or visual TF guard mirrors `/bimodal/odom`; real mode requires external odom |
| covariance handling | NO | planners ignore covariance; fake odom publishes no meaningful covariance |
| localization health monitoring | PARTIAL | TF guard status reports odom age only; no covariance/drift health |

Required answers:

- localization_algorithm_present=NO
- localization_source=EXTERNAL_OR_FAKE_EXECUTOR
- fake_localization_used=YES
- real_odom_required=YES for real data/live use
- real_tf_required=YES for non-map-frame raw sensors and proper robot frame chain
- map_to_odom_provider=visual_tf_guard_node static identity in demo/shadow; EXTERNAL required for real localization
- odom_to_base_link_provider=fake_path_executor_node or visual_tf_guard_node from `/bimodal/odom`; EXTERNAL required for real robot
- sensor_extrinsic_provider=visual_tf_guard_node/static TF in demo; EXTERNAL calibration required for real robot
- localization_failure_recovery_present=NO
- localization_covariance_used=NO

localization_feasibility=PASS_EXTERNAL_LOCALIZATION_REQUIRED

Strict conclusion: the project cannot independently complete localization. It can consume external odometry/pose/TF and can run synthetic/fake pose demos.
