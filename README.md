WARNING: This revision is deprecated. It builds and launches, but RViz observation showed that exploration may stall and robot motion is not reliable. Do not use this revision as a valid baseline. Wait for V1C emergency fix.

# GROUND_Planning: ROS2 Humble Ground Robot Autonomous Exploration Baseline

This repository archives the `Ground_Explore_v1` baseline for ground robot autonomous exploration in simulation.

The baseline integrates:

- `m-explore-ros2` frontier exploration
- Nav2 `NavigateToPose`
- SLAM Toolbox online mapping
- TurtleBot3 Waffle in Gazebo Classic
- RViz2 visualization

The current version is a reproducible baseline, not a final optimized planner. It is intended as a known-good checkpoint before longer metrics runs and replanning-speed optimization.

## System Environment

- Ubuntu 22.04
- ROS2 Humble
- Gazebo Classic
- RViz2
- Nav2
- SLAM Toolbox
- TurtleBot3
- m-explore-ros2

## Technical Route

```text
/scan + /odom + /tf
        |
        v
SLAM Toolbox
        |
        v
/map
        |
        v
m-explore-ros2 frontier exploration
        |
        v
Nav2 NavigateToPose
        |
        v
/cmd_vel
        |
        v
TurtleBot3 Gazebo
```

## One-Command Reproduction

```bash
git clone https://github.com/PerryFish/GROUND_Planning.git
cd GROUND_Planning
bash scripts/reproduce_from_clean_clone.sh
```

`reproduce_from_clean_clone.sh` installs or reports required dependencies, builds `explore_lite`, and prints the manual launch commands. Topic checks require the simulator stack to be running.

## Manual Run

```bash
cd ~/ZHY/Ground_Explore_v1
bash scripts/install_ground_explore_deps.sh
bash scripts/build_ground_explore.sh
bash scripts/run_tb3_nav2_slam.sh
bash scripts/run_m_explore.sh
bash scripts/run_rviz.sh
```

When cloned as `GROUND_Planning`, run the same scripts from that repository root:

```bash
cd GROUND_Planning
bash scripts/build_ground_explore.sh
bash scripts/run_tb3_nav2_slam.sh
bash scripts/run_m_explore.sh
bash scripts/run_rviz.sh
```

## Verification

```bash
bash scripts/check_ground_explore_topics.sh
bash scripts/run_smoke_test_180s.sh
```

Expected core topics/actions:

- `/map`
- `/scan`
- `/odom`
- `/tf`
- `/tf_static`
- `/cmd_vel`
- `/explore/frontiers`
- `/navigate_to_pose`

## Current Baseline Status

- build: PASS
- Gazebo `turtlebot3_waffle`: PASS
- SLAM `/map`: PASS
- Nav2 `NavigateToPose`: PASS
- m-explore `/explore/frontiers`: PASS
- `/cmd_vel` nonzero: PASS
- RViz visual: PASS by user observation
- exploration behavior: PASS by user observation
- return to initial pose: PASS by user observation

Codex smoke test evidence is archived in:

- `reports/GROUND_EXPLORE_V1_FINAL_REPORT.md`
- `reports/G6_smoke_test_180s.md`
- `test-log/baseline_summary_only/smoke_test_180s_summary.md`

## Known Issues

- Replanning speed is not fast enough yet.
- The robot can occasionally get stuck, then recover through replanning.
- Nav2 `failed to create plan` frequency still needs longer-run confirmation.
- This version is a baseline checkpoint, not the final optimized version.

## Next Steps

- V1B: long-run 900s baseline metrics
- V1C: Nav2 costmap and recovery parameter optimization
- V1D: frontier goal selection and replanning speed optimization
- V2: replace TurtleBot3 with the real ground vehicle model and interfaces

## Safety Scope

This baseline is simulation-only:

- No real robot is connected.
- No real chassis controller is launched.
- No hardware actuator or motor command interface is used.
- `/cmd_vel` is generated only inside the Gazebo/Nav2 simulation loop.
