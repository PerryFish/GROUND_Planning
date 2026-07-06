# R1 Previous Result Recovery

Generated: 2026-06-30T10:34:30+08:00

## Recovery Sources

Read existing E-series reports, final explore-lite fix report, and latest test-log summaries. Missing expected files:

- `test-log/latest/topic_check.md`
- `test-log/latest/smoke_test_180s_summary.md`

## Recovered Status Table

| Field | Recovered Value |
|---|---|
| tb3_nav2_slam_startup | FAIL |
| gazebo_alive | FAIL |
| turtlebot_spawned | FAIL |
| nav2_managed_nodes_active | PASS |
| map_topic | FAIL |
| scan_topic | FAIL |
| odom_topic | FAIL |
| tf_topic | FAIL |
| navigate_to_pose_action | PASS_FROM_2026-06-29_20:20_SUMMARY / FAIL_IN_CURRENT_CLI |
| install_setup_after | PASS |
| explore_lite_pkg_visible | PASS |
| explore_lite_launch_visible | PASS |
| nav2_manual_goal_result | FAIL |
| manual_goal_accepted | FAIL |
| nav2_plan_seen | FAIL |
| manual_cmd_vel_nonzero_seen | FAIL |
| manual_odom_moved_distance_m | 0 |
| explore_node | FAIL |
| frontier_generated | FAIL |
| explore_goal_sent | FAIL |
| explore_goal_accepted | FAIL |
| explore_cmd_vel_nonzero_seen | FAIL |
| explore_odom_moved_distance_m | 0 |
| costmap_out_of_bounds_warning | YES_IN_E_REPORTS / NO_IN_LATEST_20:20_STARTUP_SUMMARY |
| current_root_cause | Previous run fixed explore_lite build/source, but the latest startup did not spawn TurtleBot3 or publish odom/scan/tf/map; manual and explore goal validation could not run against a valid core. |

## Important Recovered Timeline

Earlier E reports at around 2026-06-29 16:50 said:

- previous log evidence showed Gazebo/TB3/Nav2/SLAM had reached active state once
- current launch PID was no longer alive
- before E1, v4 workspace did not contain usable `explore_lite`
- E1 fixed build/source and made package/launch visible

Latest `test-log/latest/tb3_nav2_slam_startup_summary.md` was later refreshed at 2026-06-29T20:20:47+08:00 and showed:

- `launch_pid_alive=PASS`
- `navigate_to_pose_action=PASS`
- `nav2_managed_nodes_active=PASS`
- `turtlebot_spawned=FAIL`
- `scan_topic=FAIL`
- `odom_topic=FAIL`
- `tf_topic=FAIL`
- `map_topic=FAIL`
- `tb3_nav2_slam_startup=FAIL`

## Recovered Previous PASS/PARTIAL/FAIL

```text
Gazebo/TB3/Nav2/SLAM previous log core=PASS_ONCE
current_latest_core=FAIL
explore_lite_build=PASS
explore_lite_pkg_visible=PASS
explore_lite_launch_visible=PASS
env_source_fix=PASS
gazebo_clean_model_path=PASS
nav2_manual_goal_result=FAIL
explore_frontier_goal_flow=FAIL
explore_closure_validation_300s=PARTIAL
costmap_out_of_bounds_warning=YES_IN_E6
```

## R1 Result

previous_result_recovery=PASS
minimum_recovered_blocker=core startup is not producing Gazebo/TB3 odom/scan/tf/map
can_continue_to_R2=YES
