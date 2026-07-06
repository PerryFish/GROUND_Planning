# S1 Core Detection Logic Fix

Generated: 2026-06-30T11:46:30+08:00

## Modified Scripts

- `scripts/run_tb3_nav2_slam.sh`
- `scripts/test_nav2_manual_goal.sh`
- `scripts/diagnose_planning_chain.sh`

## Fixed Misuse

Removed or weakened the incorrect hard gate:

```text
pgrep controller_server
pgrep planner_server
pgrep bt_navigator
```

Nav2 component nodes are now checked through:

- `ros2 node list`
- `ros2 lifecycle get`
- `ros2 action list`
- `ros2 topic list`

## New Core Runtime Rule

`core_runtime_ready=PASS` requires:

- `/gazebo` ROS node
- `/slam_toolbox` ROS node
- `/controller_server` ROS node
- `/planner_server` ROS node
- `/bt_navigator` ROS node
- `/scan`
- `/odom`
- `/tf`
- `/map`
- `/navigate_to_pose`
- Nav2 lifecycle active for managed nodes

## New TB3 Spawn Rule

`turtlebot_spawned=PASS` is based on at least two evidence classes:

- successful spawn log
- TB3 ROS nodes
- `/scan` publisher
- `/odom` publisher
- TF evidence

## New Odom/TF Rule

`odom_tf_valid` checks several TF chains and no longer fails only because `odom -> base_link` is unavailable:

- `odom -> base_footprint`
- `odom -> base_link`
- `base_footprint -> base_link`
- `map -> odom`
- `map -> base_footprint`
- `map -> base_link`

## Remaining Legacy Mentions

Some older long-validation scripts still mention `core_processes_alive`, but the three scripts needed for this turn's startup/manual-goal path were fixed.

pgrep_nav2_component_misuse_fixed=YES
startup_internal_contradiction_logic_fixed=YES
