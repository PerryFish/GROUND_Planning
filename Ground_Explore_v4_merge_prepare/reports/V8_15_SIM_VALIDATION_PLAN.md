# V8.15 Simulation Validation Plan

stage=GROUND_EXPLORE_V4_V8_15_SIM_VALIDATION_AND_VISUAL_EVIDENCE_PACKAGE
root=/home/nuaa/ZHY/Ground_Explore_v4
algorithm_modified=NO
real_robot_connected=NO
real_cmd_vel_published=NO
scope=TurtleBot3 Gazebo simulation only

## Entry Point

Preferred stable entrypoint order:

1. scripts/host_run_persistent_interactive_rviz_return_home_v8_14_1.sh
2. scripts/host_run_persistent_interactive_rviz_return_home_v8_14.sh

This validation layer does not edit the V8.14 algorithm, Nav2 main parameter chain, SLAM algorithm, explore_lite core logic, or Gazebo world.

## Evidence Flow

1. Create `test-log/v8_15_sim_validation_TIMESTAMP`.
2. Record ROS/display/git/runtime environment.
3. Run the selected V8.14/V8.14.1 stable simulation flow with bounded validation environment variables.
4. Collect metrics from stable summaries, watchdog JSON, return-home JSON, RViz/Gazebo logs, and ROS graph snapshots.
5. Capture visual evidence when screenshot tools and display are available. Screenshot failure is nonfatal.
6. Export `latest_v8_15_sim_validation_evidence_package.tar.gz`.

## One Command

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/host_run_v8_15_sim_validation.sh
```

