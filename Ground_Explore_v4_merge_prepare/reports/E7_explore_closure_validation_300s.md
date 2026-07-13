# Ground Explore V4 E7 Explore Closure Validation 300s

Generated: 2026-06-29T16:48:58+08:00

## Result

core_processes_alive=FAIL
explore_lite_pkg_visible=PASS
nav2_manual_goal_result=FAIL
manual_cmd_vel_nonzero_seen=FAIL
manual_odom_moved_distance_m=0
explore_node=FAIL
frontier_generated=FAIL
explore_goal_sent=FAIL
explore_goal_accepted=FAIL
explore_cmd_vel_nonzero_seen=FAIL
explore_odom_moved_distance_m=0
costmap_out_of_bounds_warning=YES
explore_closure_validation_300s=PARTIAL
root_cause=core processes or explore_lite package are not available in this run; start tb3_nav2_slam first and rerun validation.

## Script

Created:

```text
/home/nuaa/ZHY/Ground_Explore_v4/scripts/run_explore_closure_validation_300s.sh
```

It does not kill TB3/Nav2/SLAM. It only cleans explore_lite, verifies core status, runs planning diagnostics, runs manual goal, starts explore_lite when manual goal passes, and samples closure metrics for 300 seconds.

Current output:

```text
/home/nuaa/ZHY/Ground_Explore_v4/test-log/latest/explore_closure_validation_300s_summary.md
```
