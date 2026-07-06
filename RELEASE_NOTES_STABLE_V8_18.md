# Release Notes Stable V8.18

Release name: `ground_explore_v4_stable_v8_18_ctrlc_rviz_shutdown_safe`

Branch: `stable/v8.18-ctrlc-rviz-shutdown-safe`

Tag: `stable-v8.18-ctrlc-rviz-shutdown-safe`

## Summary

V8.18 is a stable simulation release based on the validated V8.14 exploration chain. The main V8.18 change is a shutdown-safe entrypoint that prevents RViz keepalive from repeatedly reopening RViz after Ctrl+C.

## Stable Baseline

- Gazebo simulation startup is available.
- RViz startup and interactive observation are available.
- SLAM and `map->odom` are available.
- Nav2 and manual goal execution are available.
- `explore_lite` plus watchdog exploration is available.
- Return-home logic has been added.
- Current planning and exploration behavior is considered satisfactory for this simulation baseline.

## V8.18 Change

- Added/validated shutdown-safe run entrypoint:
  `scripts/host_run_v8_18_forced_host_sim_validation_shutdown_safe.sh`
- Added/validated V8.18 emergency stop entrypoint:
  `scripts/emergency_stop_ground_v8_18.sh`
- Added/validated RViz keepalive stop helper:
  `scripts/stop_rviz_keepalive_v8_18.sh`

## Run Command

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4 && FORCE_HOST_VALIDATION=YES bash scripts/host_run_v8_18_forced_host_sim_validation_shutdown_safe.sh
```

## Emergency Stop

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/emergency_stop_ground_v8_18.sh
```

## Real Robot Status

This is not a real robot active-control release. It remains a Gazebo simulation release. P1/P2/P3 follow-up work is required before real hardware use, including sensor checks, TF checks, odom checks, safety limits, emergency stop validation, and command-chain validation.

