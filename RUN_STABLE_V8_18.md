# Run Stable V8.18

Stable version: `V8.18`

Stable name: `ground_explore_v4_stable_v8_18_ctrlc_rviz_shutdown_safe`

## Start Simulation Exploration

Use this command on the host Ubuntu 22.04 desktop terminal:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4 && FORCE_HOST_VALIDATION=YES bash scripts/host_run_v8_18_forced_host_sim_validation_shutdown_safe.sh
```

The command is intentionally host-gated. Gazebo, RViz, SLAM, Nav2, and exploration should be started only from a normal graphical terminal with ROS2 Humble and display access.

## Emergency Stop

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/emergency_stop_ground_v8_18.sh
```

## After GitHub Clone

```bash
git clone -b stable/v8.18-ctrlc-rviz-shutdown-safe https://github.com/PerryFish/GROUND_Planning.git
cd GROUND_Planning
FORCE_HOST_VALIDATION=YES bash scripts/host_run_v8_18_forced_host_sim_validation_shutdown_safe.sh
```

## Notes

- V8.18 uses the V8.14 validated simulation exploration baseline.
- V8.18 adds shutdown-safe Ctrl+C handling for RViz keepalive.
- This remains a Gazebo simulation release.
- Do not use this branch for direct real vehicle active control.
- Real robot deployment still needs P1/P2/P3 validation of sensors, TF, odom, and safety chain behavior.

