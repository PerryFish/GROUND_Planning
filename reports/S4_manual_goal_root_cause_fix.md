# S4 Manual Goal Root Cause Fix

Generated: 2026-06-30T11:48:00+08:00

## Status

nav2_manual_goal_result=NOT_RUN
manual_goal_fix_applied=NO
nav2_param_patch=NO
m_explore_patch=NO

## Reason

Manual goal did not run because `core_runtime_ready=FAIL`.

The actual failing gate in the single-run window:

- `/gazebo` node missing
- `/navigate_to_pose` action missing
- Nav2 lifecycle not active
- `gzserver` exited with code 255
- spawn service failed

## Next Fix Target

Fix or rerun core startup in a normal host terminal. Do not continue to explore_lite until `core_runtime_ready=PASS` and manual goal passes.
