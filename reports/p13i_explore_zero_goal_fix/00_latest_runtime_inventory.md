# Latest runtime inventory

Latest real host smoke: `/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping/reports/p13c_clean_full_pipeline/v6_p13c_smoke_20260712_160054_248519392_322526`.

The run completed all startup/liveness gates through explore_lite and returned main rc 0 even though `smoke_summary.json` was `NOT_PASS`. Runtime processes had no unexpected early exit or PID mismatch and cmd_vel remained zero.

`explore_lite.log` has 20 lines. Its functional sequence is: map wait at line 1, NavigateToPose server wait at line 2, no further activity for the 260-second observation window, then SIGINT and an unconditional “Connected” message during shutdown. There are no frontier, map-error, TF-error, or goal-send lines before cleanup. The guard log is empty. Planner logs show configure/activate and Navfn plugin creation.

```text
explore_lite_log_last_200_lines=ALL_20_LINES_COPIED_TO_evidence/pre_fix_explore_lite.log
explore_lite_error_messages=INVALID_CONTEXT_ERRORS_ONLY_AFTER_CLEANUP_SIGINT
explore_lite_warning_messages=NONE_BEFORE_CLEANUP
explore_lite_frontier_messages=0
explore_lite_map_messages=WAITING_FOR_MAP_THEN_PROGRESSED
explore_lite_tf_messages=0
explore_lite_action_messages=WAITING_FOR_MOVE_BASE_SERVER;CONNECTED_ONLY_AFTER_SIGINT
guard_log_last_100_lines=EMPTY
planner_log_action_creation_lines=NO_EXPLICIT_ACTION_CREATION_LOG
planner_log_lifecycle_state=ACTIVE
```
