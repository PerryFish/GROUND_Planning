# Run Stable V8.14

## Before Running

Use Ubuntu 22.04 with ROS2 Humble, Gazebo Classic, RViz2, TurtleBot3 simulation packages, Nav2, SLAM Toolbox, and explore_lite available in the ROS environment.

Optional cleanup before a run:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/emergency_stop_ground_v8_14.sh
```

## Start V8.14

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/host_run_persistent_interactive_rviz_return_home_v8_14.sh
```

## RViz Interaction

- Mouse wheel: zoom.
- Left drag: rotate the Orbit view.
- Middle drag: pan.
- Fixed Frame uses `map`.
- If the map is not visible immediately, wait for SLAM to publish `/map`.

## Run Completion

The pipeline performs Gazebo startup, stable lock, SLAM, Nav2 parameter validation, manual goal validation, autonomous exploration, return home, and final visual hold.

After exploration and return home, Gazebo and RViz stay open by default for observation. The default final visual hold is controlled by `V8_14_FINAL_VISUAL_HOLD_SEC`.

## Stop

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/emergency_stop_ground_v8_14.sh
```

## Results

Summary:

```bash
/home/nuaa/ZHY/Ground_Explore_v4/test-log/latest/PERSISTENT_INTERACTIVE_RVIZ_RETURN_HOME_V8_14_FINAL_SUMMARY.md
```

Debug package:

```bash
/home/nuaa/ZHY/Ground_Explore_v4/latest_persistent_interactive_rviz_return_home_v8_14_package.tar.gz
```
