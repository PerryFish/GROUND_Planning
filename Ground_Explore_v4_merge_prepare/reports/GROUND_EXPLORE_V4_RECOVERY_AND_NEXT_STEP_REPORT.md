# GROUND_EXPLORE_V4 Recovery And Next Step Report

Generated: 2026-06-30T10:37:00+08:00

## Why Recovery Audit First

The previous Codex terminal output was missing. This run first reconstructed what happened from `reports/`, `test-log/latest`, `scripts/`, `config/`, debug package state, and git status before doing any new long validation or code changes.

## What Previous Codex Changed

Recovered previous script changes:

- `scripts/env_ground_explore.sh`
- `scripts/run_tb3_nav2_slam.sh`
- `scripts/run_m_explore.sh`
- `scripts/test_nav2_manual_goal.sh`
- `scripts/run_explore_closure_validation_300s.sh`
- `scripts/export_ground_debug_package.sh`

Recovered previous config addition:

- `config/explore_lite_ground_v4.yaml`

Recovered previous reports:

- `reports/E0_current_runtime_audit.md`
- `reports/E1_explore_lite_build_source_fix.md`
- `reports/E2_env_source_and_path_fix.md`
- `reports/E3_tb3_startup_truthful_status_fix.md`
- `reports/E4_nav2_manual_goal_validation.md`
- `reports/E5_explore_lite_frontier_goal_validation.md`
- `reports/E6_costmap_bounds_diagnosis.md`
- `reports/E7_explore_closure_validation_300s.md`
- `reports/GROUND_EXPLORE_V4_EXPLORE_LITE_FIX_REPORT.md`

m-explore source code modification:

- NO. The source tree was copied into the v4 workspace and built, but previous report records `m_explore_patch=NO`.

## Previous Result Recovered

```text
explore_lite_build=PASS
explore_lite_pkg_visible=PASS
explore_lite_launch_visible=PASS
nav2_manual_goal_result=FAIL
explore_frontier_goal_flow=FAIL
explore_closure_validation_300s=PARTIAL
costmap_out_of_bounds_warning=YES_IN_E_REPORTS
latest_core_startup=FAIL
```

The key recovery point is that the original `explore_lite` build/source issue was fixed, but valid manual/explore testing did not occur against a fully running Gazebo/TB3/Nav2/SLAM core.

## Current State

Current `explore_lite` check:

```text
ros2 pkg prefix explore_lite=PASS
ros2 launch explore_lite explore.launch.py --show-args=PASS
```

Current core restart:

```text
launch_pid_alive=PASS
gazebo_node=FAIL
turtlebot_spawned=FAIL
scan_topic=FAIL
odom_topic=FAIL
tf_topic=FAIL
map_topic=FAIL
navigate_to_pose_action=FAIL
nav2_managed_nodes_active=PASS
tb3_nav2_slam_startup=FAIL
```

Direct log evidence:

```text
gzserver process has died, exit code 255
local_costmap timed out waiting for transform from base_link to odom
```

## This Run Actions

New build:

- NO. Not needed because `explore_lite` package and launch are visible.

Script modifications:

- YES. Repaired `scripts/export_ground_debug_package.sh` so it no longer deletes existing `test-log/debug_package_manifest`.
- YES. Added executable `scripts/run_explore_short_validation_90s.sh`.

Manual goal:

- NOT_RUN. Core startup failed, so manual NavigateToPose would be invalid.

explore_lite:

- NOT_RUN. Manual goal did not pass and core was not valid.

90 second short validation:

- NOT_RUN. R3 core restart failed.

## Current Root Cause

The current smallest unclosed link is Gazebo/TB3 core startup: `gzserver` exits with code 255, TurtleBot3 does not spawn, and `/odom` plus odom TF never appear. `explore_lite` is already build/source visible and should not be the next repair target until core is stable again.

## Next Step Decision

recommended_next_step=RERUN_CORE_STARTUP

Reason:

- Do not rebuild `explore_lite`; it is visible.
- Do not run manual goal yet; `/odom`, `/tf`, and `/navigate_to_pose` are not valid.
- Do not run explore_lite yet; manual goal has not passed.
- Do not run 300 second validation yet; core failed the short startup gate.

## Recommended Commands

Most important next command:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4 && GROUND_EXPLORE_CLEAN_GAZEBO_PATH=1 bash scripts/run_tb3_nav2_slam.sh
```

Then inspect:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4 && cat test-log/latest/tb3_nav2_slam_startup_summary.md && tail -120 test-log/latest/tb3_nav2_slam.log
```

Only if startup passes:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/test_nav2_manual_goal.sh
```

Only if manual goal passes:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/run_explore_short_validation_90s.sh
```
