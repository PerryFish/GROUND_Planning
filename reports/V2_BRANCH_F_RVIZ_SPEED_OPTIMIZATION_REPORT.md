# V2 Branch F RViz Speed Optimization Report

- Date: 2026-06-26
- Workspace: /home/nuaa/ZHY/Ground_Explore_v2

## Added

- `rviz/v2_fast_observe.rviz`
- `scripts/run_v2_fast_rviz_observe.sh`

## Behavior

- Lightweight RViz display set
- Kept map, TF, RobotModel, LaserScan, and core Nav2 visibility
- Reduced heavy overlays and secondary display load

## Main Wrapper

- Supports `GROUND_EXPLORE_RVIZ_MODE=fast|full`
