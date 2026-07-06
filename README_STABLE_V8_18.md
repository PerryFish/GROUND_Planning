# Ground Explore V4 Stable V8.18

Stable version: `ground_explore_v4_stable_v8_18_ctrlc_rviz_shutdown_safe`

This is the V8.18 stable Gazebo simulation release for the Ground_Explore_v4 ground robot exploration stack.

## Baseline

- The simulation exploration algorithm baseline comes from V8.14.
- Gazebo startup, RViz startup, interactive RViz observation, SLAM, `map->odom`, Nav2 manual goals, `explore_lite`, watchdog exploration, and return-home logic were already validated in the V8.14 stable line.
- V8.18 keeps that baseline and adds a shutdown-safe entrypoint for the Ctrl+C RViz keepalive issue.

## V8.18 Focus

V8.18 addresses the case where pressing Ctrl+C after a host validation run could leave the RViz keepalive path active and repeatedly reopen RViz. The recommended V8.18 entrypoint writes shutdown/keepalive stop flags and calls the V8.18 RViz keepalive stop helper during normal exit and interrupt handling.

## Recommended Run Command

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4 && FORCE_HOST_VALIDATION=YES bash scripts/host_run_v8_18_forced_host_sim_validation_shutdown_safe.sh
```

## Recommended Emergency Stop

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/emergency_stop_ground_v8_18.sh
```

## Scope

This release is still a Gazebo simulation version. It is not intended for direct active control of a real ground vehicle.

Real robot deployment requires later P1/P2/P3 validation for sensors, TF, odom, hardware safety limits, emergency stop behavior, and the complete command safety chain before any active `/cmd_vel` control is allowed.

## GitHub Clone And Run

```bash
git clone -b stable/v8.18-ctrlc-rviz-shutdown-safe https://github.com/PerryFish/GROUND_Planning.git
cd GROUND_Planning
FORCE_HOST_VALIDATION=YES bash scripts/host_run_v8_18_forced_host_sim_validation_shutdown_safe.sh
```

If RViz or Gazebo cannot start, confirm the command is being run from a normal Ubuntu graphical terminal with display access, not from a restricted Codex/sandbox terminal.

