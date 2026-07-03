# S2 Core Manual Goal Once Script

Generated: 2026-06-30T11:47:00+08:00

## Created Script

- `scripts/run_core_manual_goal_once.sh`

Executable:

- YES

## Behavior

The script:

- avoids killing Codex
- cautiously cleans simulation-related processes only
- creates a fresh timestamped run directory under `test-log/`
- updates `test-log/latest`
- records environment and run id
- starts `run_tb3_nav2_slam.sh`
- reads the startup summary
- performs a second ROS graph/lifecycle/action check in the same run window
- runs `test_nav2_manual_goal.sh` only if startup is valid or the core-ready override applies
- writes `test-log/latest/core_manual_goal_once_summary.md`

## Output Fields

The summary contains startup, core runtime, manual goal, cmd_vel, odom movement, and root cause fields requested in the prompt.

single_run_validation_script=PASS
