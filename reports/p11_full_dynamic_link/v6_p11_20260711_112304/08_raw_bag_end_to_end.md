# Raw Bag End To End

Result: `NOT_RUN_BLOCKED_BY_DERIVED_DYNAMIC_PLANNER_STAGE`.

P11 did not run a raw bag end-to-end replay after the derived bag full dynamic link because the derived chain failed the safe canonical map / planner acceptance condition. Running raw FAST-LIVO again would not fix the downstream canonical map safety blocker, and P11 does not use synthetic data or unsafe planner relaxations to force a pass.

P10 remains the evidence that raw `/livox/lidar` and `/livox/imu` can generate FAST-LIVO LIO-only `/aft_mapped_to_init` and `/cloud_registered`.
