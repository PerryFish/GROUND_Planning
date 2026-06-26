# V2 Branch E Large Scene Benchmark World Report

- Date: 2026-06-26
- Workspace: /home/nuaa/ZHY/Ground_Explore_v2

## Added Worlds

- `worlds/benchmarks/ground_large_corridor_maze.world`
- `worlds/benchmarks/ground_large_rooms.world`
- `worlds/benchmarks/ground_large_warehouse.world`

## Intent

- Larger than the baseline area
- Suitable for TurtleBot3 2D lidar exploration
- Includes corridors, rooms, and warehouse-style occlusion
- Does not modify the exploration algorithm core

## Added Launchers

- `scripts/run_v2_benchmark_large_corridor_maze_visual.sh`
- `scripts/run_v2_benchmark_large_rooms_visual.sh`
- `scripts/run_v2_benchmark_large_warehouse_visual.sh`

## Metrics Tools

- `scripts/record_v2_exploration_metrics.py`
- `scripts/run_v2_large_scene_metrics_observer.sh`
