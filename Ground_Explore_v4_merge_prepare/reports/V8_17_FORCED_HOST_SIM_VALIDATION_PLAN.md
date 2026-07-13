# V8.17 Forced Host Simulation Validation Plan

stage=GROUND_EXPLORE_V4_V8_17_FORCED_HOST_SIM_VALIDATION_EVIDENCE_RUNNER
root=/home/nuaa/ZHY/Ground_Explore_v4
algorithm_modified=NO
real_robot_connected=NO
real_cmd_vel_published=NO
codex_runtime_gazebo_rviz_allowed=NO

## Purpose

V8.17 fixes the V8.16 over-conservative environment guard. Environment checks are warning-only by default, so a user can force the known-good V8.14 simulation validation from a normal Ubuntu graphical terminal.

## User Command

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4 && FORCE_HOST_VALIDATION=YES bash scripts/host_run_v8_17_forced_host_sim_validation.sh
```

## Rules

- `network_interface_query=FAIL` is a warning, not a blocker.
- `operation_not_permitted_risk=YES` is a warning, not a blocker.
- `FORCE_HOST_VALIDATION=YES` is required to run Gazebo/RViz/Nav2.
- `V8_17_ABORT_ON_ENV_RISK=YES` is the only environment-risk setting that may block the run.
- Codex must not run the V8.17 host validation command.

## Package

`/home/nuaa/ZHY/Ground_Explore_v4/latest_v8_17_forced_host_sim_validation_package.tar.gz`

