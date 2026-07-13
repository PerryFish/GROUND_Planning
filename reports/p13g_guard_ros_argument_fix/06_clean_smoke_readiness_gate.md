# Clean smoke guard readiness gate

The guard startup now has three ordered gates:

1. `VERIFY_GOAL_GUARD_ALIVE`: PID/start-time and fatal-log validation.
2. `VERIFY_GOAL_GUARD_NODE_READY`: exact `/p13c/explore_goal_guard` node discovery.
3. `VERIFY_NAVIGATE_TO_POSE_ACTION_READY`: exactly one `/navigate_to_pose` action server.

Only after all three pass can `START_EXPLORE` execute. Action timeout emits `P13C_SMOKE_FAILURE_CLASS=GUARD_ACTION_NOT_READY` and points to the guard log.

