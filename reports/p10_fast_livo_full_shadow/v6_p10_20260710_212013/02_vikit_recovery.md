# Vikit Recovery

Result: `PASS_WITH_WARNINGS`.

Local search found `vikit_ros` in old V4 ROS2 sources but did not find a same-lineage complete `vikit_common` package. Network clone attempts for ROS2 Vikit and FAST-LIVO2 reference sources were attempted and logged, but GitHub access was unavailable in this environment.

Selected recovery for Route A1:
- `vikit_ros`: local recovered V4 ROS2 package.
- `vikit_common`: validation-only compatibility subset matching the include/API surface required by the recovered FAST-LIVO and `vikit_ros` build.
- `sophus_compat`: validation-only modern `sophus/se3.hpp` subset sufficient for the used SE3d calls.
- `g2o_compat`: validation-only build/link compatibility layer; graph optimization/loop closure effectiveness is not proven.

Build evidence:
- `logs/02_vikit_build_retry1.log`
- `logs/02_vikit_ros_build_retry2.log`
- `logs/02_vikit_consumer_test.log`

Warnings:
- Vikit pair is not proven same-lineage.
- Compatibility packages are sufficient for this LIO-only replay build, not a general replacement for upstream Vikit/Sophus/g2o.
