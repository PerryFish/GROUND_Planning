# V2 R2 Initial Script Audit

## Restored Commit

`094be249c237d6f38bca9fc0c2d04800f68696bf`

## Project Structure

- ROS workspace: `ros2_ws`
- m-explore source: `ros2_ws/src/m-explore-ros2`
- Top-level launch directory: not present
- Top-level rviz directory: not present
- Top-level params directory: not present

## Original Visual Entry Points

The original manual visual workflow is split across three scripts:

1. `scripts/run_tb3_nav2_slam.sh`
   - Runs `ros2 launch nav2_bringup tb3_simulation_launch.py slam:=True use_rviz:=False headless:=True`
   - Starts TurtleBot3 Gazebo, SLAM Toolbox, and Nav2.
2. `scripts/run_m_explore.sh`
   - Waits for `/map`, `/tf`, `/scan`, `/odom`, and `/navigate_to_pose`.
   - Runs `ros2 launch explore_lite explore.launch.py`.
3. `scripts/run_rviz.sh`
   - Runs `rviz2`, using `/opt/ros/humble/share/nav2_bringup/rviz/nav2_default_view.rviz` when present.

## Dangerous Global Cleanup

- `scripts/run_smoke_test_180s.sh` contains global `pkill -f` cleanup for Gazebo, RViz, Nav2, SLAM, and explore processes.
- The manual entry scripts above do not contain global `pkill`.

## Wrapper Decision

A no-kill wrapper is required and will be used. It will not call `scripts/run_smoke_test_180s.sh`; it will extract the original core launch commands and record only wrapper-owned process PIDs.

