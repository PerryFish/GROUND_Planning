# R5 Explore Short Validation 90s

Generated: 2026-06-30T10:36:30+08:00

## Script Status

Created:

- `scripts/run_explore_short_validation_90s.sh`

Executable:

- YES

Script properties:

- uses `set -u` and `set -o pipefail`
- does not use bare `set -e`
- uses finite `timeout`
- starts `tb3_nav2_slam` only when core is not detected
- checks `explore_lite`
- runs `diagnose_planning_chain.sh`
- runs `test_nav2_manual_goal.sh`
- starts `run_m_explore.sh` only when manual goal passes
- samples odom, cmd_vel, frontier, goal, action, plan, and costmap warning fields for 90 seconds
- writes `test-log/latest/explore_short_validation_90s_summary.md`

## Execution Status

The 90 second validation was not executed in this run.

Reason:

- R3 branch 2 core restart failed.
- `gzserver` exited with code 255.
- TurtleBot3 did not spawn.
- `/odom`, `/scan`, `/tf`, `/map`, and `/navigate_to_pose` did not become valid.

Running manual goal or explore_lite after this failure would only create misleading FAIL logs.

## R5 Result

short_validation_90s=NOT_RUN
core_ready=FAIL
explore_lite_pkg_visible=PASS
nav2_manual_goal_result=NOT_RUN
explore_lite=NOT_RUN
minimum_unclosed_link=Gazebo/TB3 core startup
