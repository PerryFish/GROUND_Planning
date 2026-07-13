# Host smoke assessment

- Environment: normal host execution, ROS domain 195, existing domain reused.
- Initial graph: ROS CLI rc 0, critical instances 0, duplicate critical names 0.
- Main flow: rc 2 at `READINESS_GATE`; cleanup rc 0.
- Readiness: clock received, map not received, overall not ready.
- Safety: nonzero cmd_vel count 0; PID command mismatch count 0; SIGTERM count 0.
- Cleanup: one stale PID, the planar TF bridge that had already crashed.
- Planner/frontier/guard/path and visualization acceptance metrics are unavailable because their startup stages were never reached.
- Duplicate critical publisher count was not produced by this failed run and is therefore `UNKNOWN`, not assumed zero.

Result: `BLOCKED_BY_PLANAR_TF`.

