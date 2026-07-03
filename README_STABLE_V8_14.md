# Ground_Explore_v4 Stable V8.14

Stable version: V8.14

Environment:
- Ubuntu 22.04
- ROS2 Humble
- Gazebo Classic
- RViz2
- TurtleBot3 Gazebo simulation
- Nav2
- SLAM Toolbox
- explore_lite with exploration watchdog

Stable functions:
- Gazebo startup
- TurtleBot3 spawn
- Interactive RViz visualization
- SLAM mapping
- Nav2 path planning
- Manual goal validation
- Autonomous exploration
- Watchdog recovery for stalled exploration
- Return home
- Emergency stop
- Debug package export

Run:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/host_run_persistent_interactive_rviz_return_home_v8_14.sh
```

Emergency stop:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/emergency_stop_ground_v8_14.sh
```

Result files:
- `test-log/latest/PERSISTENT_INTERACTIVE_RVIZ_RETURN_HOME_V8_14_FINAL_SUMMARY.md`
- `latest_persistent_interactive_rviz_return_home_v8_14_package.tar.gz`
