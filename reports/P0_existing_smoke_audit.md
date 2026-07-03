# P0 Existing Smoke Audit

Generated: 2026-06-29T16:12:00+08:00

## Scope

- Workspace: `/home/nuaa/ZHY/Ground_Explore_v4`
- Report ID: `GROUND_EXPLORE_V4`
- This audit only reads existing `scripts/`, `reports/`, and `test-log/` state.

## Commands Executed

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4
pwd
ls -la
find scripts reports test-log -maxdepth 3 -type f | sort || true
cat test-log/latest/smoke_test_180s_summary.md || true
cat test-log/latest/topic_check.md || true
tail -200 test-log/latest/tb3_nav2_slam.log || true
tail -200 test-log/latest/m_explore.log || true
pgrep -af "gazebo|gzserver|gzclient" || true
pgrep -af "slam_toolbox" || true
pgrep -af "controller_server" || true
pgrep -af "planner_server" || true
pgrep -af "bt_navigator" || true
pgrep -af "explore" || true
```

## Existing Latest Directory

```text
latest=/home/nuaa/ZHY/Ground_Explore_v4/test-log/20260629_155257
```

This `latest` directory contains `tb3_nav2_slam.log` and launch ROS logs, but does not contain a complete `smoke_test_180s_summary.md`, `topic_check.md`, or `m_explore.log`.

## Evidence From Existing Nav2/Gazebo Log

Observed positive startup evidence:

- TurtleBot3 entity spawned: `SpawnEntity: Successfully spawned entity [turtlebot3_waffle]`
- Gazebo diff drive subscribed to `/cmd_vel`
- Gazebo diff drive advertised `/odom`
- Gazebo diff drive published odom TF between `odom` and `base_footprint`
- SLAM Toolbox registered the laser sensor
- Nav2 lifecycle manager reported: `Managed nodes are active`
- Planner server configured Navfn `GridBased`
- Global costmap subscribed to `/map` and `scan`

Observed risk evidence:

- Local costmap initially timed out waiting for `base_link -> odom`
- Global costmap warned the robot was out of bounds early in bringup
- RViz crashed later with exit code `-11`
- The launch was later interrupted by SIGINT, so no active runtime remained for live goal testing.

## Current Topic/Action/Explore State

Because latest lacks `topic_check.md`, topic/action presence cannot be trusted from the latest artifact alone. New P1 diagnostics must regenerate live graph evidence.

```text
explore_lite_started=UNKNOWN_FROM_LATEST
frontier_topic=UNKNOWN_FROM_LATEST
cmd_vel_messages=UNKNOWN_FROM_LATEST
cmd_vel_nonzero=UNKNOWN_FROM_LATEST
odom_moved=UNKNOWN_FROM_LATEST
```

## Current Core Process State

At audit time, no reliable active `gazebo`, `slam_toolbox`, `controller_server`, `planner_server`, `bt_navigator`, or `explore_lite` runtime was identified outside the command wrapper itself.

```text
gazebo_alive=FAIL
slam_toolbox_alive=FAIL
controller_server_alive=FAIL
planner_server_alive=FAIL
bt_navigator_alive=FAIL
explore_process_alive=FAIL
```

## Most Likely Current Block

The existing log proves the base Gazebo/Nav2/SLAM launch chain can partially start. The most likely planning-chain blocks requiring live diagnosis are:

1. `map -> odom -> base_footprint/base_link` TF readiness during and after Nav2 activation.
2. Robot pose being outside the current global costmap/map bounds early in bringup.
3. Missing or unstarted `explore_lite` in the current latest run.
4. Missing live verification that `/navigate_to_pose` accepts goals, produces `/plan`, produces nonzero `/cmd_vel`, and moves `/odom`.
