# V6-P6-2D-PROJECTION-TF-CLOSURE

status: BLOCKED

`ground_3d_projection_node` requires `/bimodal/map_3d/local_registered`, `/bimodal/map_3d/pointcloud`, and `/ground/odom`. These were not produced because P5 was blocked. Therefore no valid `/map` or `/ground/map_2d` OccupancyGrid exists from this real bag.

No OccupancyGrid was evaluated for free/occupied/unknown ratios, connected free space, or projection consistency.

Evidence: `06_occupancy_grid_metrics.csv`, `06_map_statistics.json`, `logs/readonly_adapter_launch.log`.
