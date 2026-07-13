# Guard Exception Fix

`host_runtime/p13/tools/p13_explore_goal_guard.py` was fixed without changing map or Nav2 algorithms.

Fixes:

- finite raw-goal check before world-to-grid;
- map snapshot with copied data, stamp, width, height, resolution, and origin;
- map data length validation;
- relocation search window clipped to map bounds;
- RLock around map/costmap/odom snapshots;
- `/ground/odom` fallback when TF lookup throws extrapolation;
- exact per-goal failure class logging;
- duplicate goal throttling;
- every raw goal gets final raw/rejection/forwarded record;
- action callback catches exceptions and rejects only the current goal.

Unit test: `host_runtime/p13c_tests/test_guard_core.py` PASS.
