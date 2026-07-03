# O4 Nav2 Manual Goal After Odom Fix

Generated: 2026-06-30T10:56:00+08:00

## Execution Status

Manual goal was not executed in this Codex run.

Reason:

- The user's host startup was suitable for the next step except for the old odom false negative and costmap warning.
- After patching, the required bounded rerun was attempted from Codex sandbox, but it did not reproduce the host-success core state.
- Running manual goal against the sandbox-failed startup would create misleading FAIL logs.

## Existing Script Check

`scripts/test_nav2_manual_goal.sh` already satisfies the key design requirement:

- it first tries `map -> base_footprint`
- falls back to `map -> base_link`
- generates a goal 0.8 m forward using current yaw
- falls back to fixed pose only if TF pose acquisition fails
- records goal accepted, plan, cmd_vel, odom movement, and root cause

## Result Fields

nav2_manual_goal_result=NOT_RUN
manual_goal_generation_method=NOT_RUN
manual_goal_accepted=NOT_RUN
nav2_plan_seen=NOT_RUN
manual_cmd_vel_nonzero_seen=NOT_RUN
manual_odom_moved_distance_m=NOT_RUN
costmap_out_of_bounds_warning=YES
costmap_bounds_blocking=UNKNOWN
root_cause=Manual goal should be run from the host-success core after rerunning the fixed startup script; Codex sandbox did not provide a valid live core.
