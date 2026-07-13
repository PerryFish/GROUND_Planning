# V8.16 Host Terminal Simulation Validation Plan

stage=GROUND_EXPLORE_V4_V8_16_HOST_TERMINAL_SIM_VALIDATION_FIX
root=/home/nuaa/ZHY/Ground_Explore_v4
algorithm_modified=NO
real_robot_connected=NO
real_cmd_vel_published=NO
codex_runtime_gazebo_rviz_allowed=NO

## Purpose

V8.16 fixes the V8.15 execution method. Gazebo/RViz validation must run from a normal Ubuntu graphical terminal, not from a restricted Codex execution sandbox.

## User Command

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/host_run_v8_16_sim_validation.sh
```

## Behavior

1. Create `test-log/v8_16_host_sim_validation_TIMESTAMP` and update `test-log/latest`.
2. Run a short environment diagnosis without starting Gazebo/RViz.
3. If the environment is restricted, write `validation_result=ENVIRONMENT_BLOCKED` and export a package.
4. If the environment is a normal host terminal, run the selected V8.14/V8.14.1 stable simulation entrypoint.
5. Always classify Gazebo failures, collect metrics, capture available visual evidence, and export a tar.gz evidence package.

## Package

`/home/nuaa/ZHY/Ground_Explore_v4/latest_v8_16_host_terminal_sim_validation_package.tar.gz`

