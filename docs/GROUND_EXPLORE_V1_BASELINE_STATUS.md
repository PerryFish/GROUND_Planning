# Ground Explore V1 Baseline Status

## Baseline Decision

Current version can be used as `Ground_Explore_v1` baseline: YES.

This repository archives the working simulation stack before algorithm or parameter optimization.

## Codex Smoke Test

The 180-second smoke test result matrix:

```text
colcon_build=PASS
nav2_launch=PASS
slam_map_topic=PASS
odom_topic=PASS
scan_topic=PASS
explore_node=PASS
frontier_topic=PASS
navigate_to_pose_action=PASS
cmd_vel_nonzero_seen=PASS
odom_moved_distance_m=0.317
odom_moved_distance_ge_0_3=PASS
map_received=PASS
smoke_test_180s=PASS
```

Key evidence:

- Gazebo spawned `turtlebot3_waffle`.
- TurtleBot3 diff-drive subscribed to `/cmd_vel`.
- TurtleBot3 diff-drive published `/odom`.
- SLAM Toolbox published `/map`.
- m-explore published `/explore/frontiers`.
- Nav2 exposed `/navigate_to_pose`.
- Nonzero `/cmd_vel` was observed.
- Odom movement exceeded 0.3 m.

## User RViz Observation

Manual RViz validation by the user:

- RViz opens normally.
- `/map` continuously expands.
- Robot moves toward unknown area boundaries.
- `/explore/frontiers` should continue to appear during exploration.
- `No frontiers found` does not appear quickly.
- The robot can complete exploration overall.
- Occasional stuck states can recover through replanning.
- After exploration, the robot can return to the initial pose.

## Known Limits

- Replanning speed is not fast enough yet.
- Occasional stuck and replanning behavior needs quantitative measurement.
- Nav2 `failed to create plan` frequency needs a longer 900s run.

## Baseline Scope

No algorithm optimization is included in this archive round. No Nav2 core algorithm or m-explore core algorithm changes are included.
