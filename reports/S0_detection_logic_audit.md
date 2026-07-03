# S0 Detection Logic Audit

Generated: 2026-06-30T11:46:00+08:00

## Current Startup Summary Contradiction

The host-provided latest startup had internal contradictions:

```text
turtlebot_spawned=FAIL
diff_drive_cmd_vel_subscribed=FAIL
odom_published=FAIL
odom_tf_published=FAIL
scan_topic=PASS
odom_topic=PASS
odom_has_publisher=PASS
odom_echo_once=PASS
odom_streaming=PASS
map_topic=PASS
navigate_to_pose_action=PASS
nav2_managed_nodes_active=PASS
```

This means some checks were based on stale or overly narrow evidence while others reflected the live ROS graph.

## Script Audit

`scripts/run_tb3_nav2_slam.sh` before this fix:

- `turtlebot_spawned`: only grepped launch log for `Successfully spawned`.
- `diff_drive_cmd_vel_subscribed`: only grepped launch log for `Subscribed to [/cmd_vel]`.
- `odom_published`: only grepped launch log for `Advertise odometry on [/odom]`.
- `odom_tf_published`: only grepped launch log for `Publishing odom transforms`.
- `odom_tf_valid`: tried a limited TF check and could fail even when `/odom` was listed/published.

`scripts/test_nav2_manual_goal.sh` before this fix:

- `core_processes_alive` required Linux process matches for `gazebo`, `controller_server`, and `slam_toolbox`.
- This is wrong for Nav2 Humble because `controller_server`, `planner_server`, and `bt_navigator` commonly run as composable ROS nodes inside `component_container_isolated`, not as standalone Linux processes.

`scripts/diagnose_planning_chain.sh` before this fix:

- Also used process checks for `slam_toolbox` and `controller_server` to set `core_processes_alive`.

## Finding

pgrep_nav2_component_misuse=YES
component_node_treated_as_linux_process=YES
startup_internal_contradiction=YES

## Required Modifications

- `scripts/run_tb3_nav2_slam.sh`
- `scripts/test_nav2_manual_goal.sh`
- `scripts/diagnose_planning_chain.sh`
- New single-window runner: `scripts/run_core_manual_goal_once.sh`
