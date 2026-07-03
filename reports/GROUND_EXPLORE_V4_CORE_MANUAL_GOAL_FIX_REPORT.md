# GROUND_EXPLORE_V4 Core Manual Goal Fix Report

Generated: 2026-06-30T11:49:00+08:00

## Problem

The startup summary and manual goal result were contradictory. The manual goal script incorrectly treated Nav2 component nodes such as `controller_server` as standalone Linux processes, causing false `core_processes_alive=FAIL`.

## S0 Audit

Confirmed incorrect process checks in:

- `scripts/test_nav2_manual_goal.sh`
- `scripts/diagnose_planning_chain.sh`

Also found startup logic relying too heavily on log grep for TB3/diff_drive while topic evidence was PASS.

## S1 Fix

Modified:

- `scripts/run_tb3_nav2_slam.sh`
- `scripts/test_nav2_manual_goal.sh`
- `scripts/diagnose_planning_chain.sh`

Core readiness now uses ROS node/topic/action/lifecycle checks, not `pgrep controller_server`.

## S2 Single-Run Script

Created:

- `scripts/run_core_manual_goal_once.sh`

It creates a clean timestamped run directory, starts core, checks graph/lifecycle/action in the same window, and only then runs manual goal.

## S3 Result

Single-run validation completed, but did not reach manual goal:

```text
core_runtime_ready=FAIL
gazebo_node=FAIL
navigate_to_pose_action=FAIL
nav2_managed_nodes_active=FAIL
nav2_manual_goal_result=NOT_RUN
```

Evidence:

```text
gzserver process has died, exit code 255
spawn service failed
```

This is no longer the old false `pgrep controller_server` failure. The current single-run blocker is Gazebo/core startup in the execution window.

## S4/S5

No manual-goal repair, Nav2 parameter patch, m-explore patch, or explore_lite trace was applied because manual goal was not sent.

## Total Table

```text
detection_logic_fixed=YES
pgrep_nav2_component_misuse_fixed=YES
startup_internal_contradiction_fixed=YES
single_run_validation_script=PASS
core_runtime_ready=FAIL
nav2_manual_goal_result=NOT_RUN
explore_lite=NOT_RUN
m_explore_patch=NO
nav2_param_patch=NO
```

## Current Minimum Unclosed Link

The scripts now distinguish OS process checks from ROS component nodes correctly. The current blocker is achieving a valid core runtime in the same run window: `/gazebo` node, `/navigate_to_pose`, and Nav2 lifecycle must be PASS before manual goal can be sent.

## Recommended Next Command

Run this from your normal host terminal:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/run_core_manual_goal_once.sh
```

If it reports `core_runtime_ready=PASS` and `nav2_manual_goal_result=PASS`, then run:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/run_m_explore.sh && sleep 15 && bash scripts/trace_explore_goal_flow.sh
```
