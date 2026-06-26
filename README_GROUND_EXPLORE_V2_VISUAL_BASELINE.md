# GROUND_EXPLORE_V2 Visual Baseline

This repository snapshot provides a reproducible ROS2 Humble simulation baseline for Ground_Explore_v2 with working RViz visualization, no-kill owned-process management, and benchmark-friendly Gazebo worlds.

## System Environment

- Ubuntu 22.04
- ROS2 Humble
- Gazebo Classic
- TurtleBot3
- Nav2
- SLAM Toolbox
- RViz2

## Clone

```bash
git clone -b ground-explore-v2-visual-baseline-20260626 https://github.com/PerryFish/GROUND_Planning.git
cd GROUND_Planning
```

If the branch name is restored with the fallback suffix, replace the branch in the command accordingly.

## Build

```bash
cd GROUND_Planning
source /opt/ros/humble/setup.bash
cd ros2_ws
colcon build --symlink-install
```

## Recommended Run

```bash
cd /home/nuaa/ZHY/Ground_Explore_v2
GROUND_EXPLORE_ROS_DOMAIN_ID=118 GROUND_EXPLORE_GAZEBO_MASTER_URI=http://127.0.0.1:11520 bash run_v2_restore_visual_nokill.sh
```

## Stop

```bash
cd /home/nuaa/ZHY/Ground_Explore_v2
bash stop_v2_restore_visual_owned.sh
```

## Why Not ROS_DOMAIN_ID=318

FastDDS can reject high domain IDs because port calculation overflows. Use `118` or another value `<=232`.

## No-Kill Rule

- No global `pkill`
- Only owned process entries in `runtime/restore_visual/owned_processes.tsv` are stopped

## RViz Views

- `rviz/v2_fast_observe.rviz`: lightweight default for faster startup
- `rviz/v2_restore_minimal_map_robot_scan.rviz`: full restore baseline

## Benchmark Worlds

- `worlds/benchmarks/ground_large_corridor_maze.world`
- `worlds/benchmarks/ground_large_rooms.world`
- `worlds/benchmarks/ground_large_warehouse.world`

## Observation Targets

- `map`
- `robot`
- `scan`
- `TF`
- Nav2 panel
- global/local planning topics when present

## Common Issues

- RViz does not show map: check Fixed Frame is `map` and `/map` exists.
- Fixed Frame error: verify SLAM is running and the transform tree is healthy.
- Gazebo port occupied: use a different `GROUND_EXPLORE_GAZEBO_MASTER_URI`.
- Robot does not move: check Nav2 state and `/navigate_to_pose`.
- Domain pollution: keep `ROS_DOMAIN_ID` isolated and `ROS_LOCALHOST_ONLY=1`.
- FastDDS error: avoid domain IDs above `232`.
- Display/GLX issue: confirm `DISPLAY` is set and RViz can reach X.
