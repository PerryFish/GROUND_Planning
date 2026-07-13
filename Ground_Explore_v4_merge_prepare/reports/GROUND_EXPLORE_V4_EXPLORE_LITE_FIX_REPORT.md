# GROUND_EXPLORE_V4 Explore Lite Fix Report

Generated: 2026-06-29T16:50:00+08:00

## Problem

Ground_Explore_v4 had log evidence that Gazebo/TB3/Nav2/SLAM could start, but m-explore was not entering the exploration loop because the v4 workspace did not provide a usable `explore_lite` overlay:

```text
WARN: /home/nuaa/ZHY/Ground_Explore_v4/ros2_ws/install/setup.bash not usable for explore_lite; m-explore packages may be unavailable
```

A second issue remains visible in Nav2 logs:

```text
Robot is out of bounds of the costmap
Sensor origin at (-2.06, -0.50) is out of map bounds (0.00, 0.00) to (4.98, 4.98)
```

## E0 Runtime Audit

Latest log evidence shows:

- TurtleBot3 waffle spawned: PASS
- diff drive subscribed `/cmd_vel`: PASS
- `/odom` published: PASS
- `odom -> base_footprint` TF published: PASS
- SLAM lifecycle active: PASS
- Nav2 lifecycle manager active: PASS
- costmap out of bounds warning: YES

Current recorded launch PID is not alive, so live topic/action validation in this run is FAIL.

## E1 Build/Source Fix

`ros2_ws/src` was empty. Network clone was unavailable, so a local m-explore source copy was placed under:

```text
/home/nuaa/ZHY/Ground_Explore_v4/ros2_ws/src/m-explore-ros2
```

Build result:

```text
colcon_build_explore_lite=PASS
explore_lite_pkg_visible=PASS
explore_lite_launch_visible=PASS
explore_lite_prefix=/home/nuaa/ZHY/Ground_Explore_v4/ros2_ws/install/explore_lite
```

## E2 Environment Fix

Updated `scripts/env_ground_explore.sh`:

- Sources Humble.
- Sources v4 install overlay when readable.
- Exports `ROS_DOMAIN_ID=58`, `RMW_IMPLEMENTATION=rmw_fastrtps_cpp`, `ROS_LOCALHOST_ONLY=1`, `TURTLEBOT3_MODEL=waffle`.
- Adds `GROUND_EXPLORE_CLEAN_GAZEBO_PATH=1` support.
- Detects inherited A_DWA Gazebo path pollution.

Observed:

```text
gazebo_model_path_polluted=YES
```

Run scripts now enable clean Gazebo model path internally.

## E3 Startup Script

`scripts/run_tb3_nav2_slam.sh` now writes:

```text
/home/nuaa/ZHY/Ground_Explore_v4/test-log/latest/tb3_nav2_slam_startup_summary.md
```

It checks launch PID, Gazebo node/process, spawn evidence, `/scan`, `/odom`, `/tf`, `/tf_static`, `/map`, `/navigate_to_pose`, Nav2 managed lifecycle, costmap warnings, and explore_lite availability.

## E4 Manual Nav2 Goal

`scripts/test_nav2_manual_goal.sh` was fixed to generate the preferred goal from TF:

```text
goal_generation_method=tf_forward_0.8m
```

Current execution result:

```text
nav2_manual_goal_result=FAIL
root_cause=core processes are not alive in the current run, so the script refused to send an invalid goal.
```

Manual goal was not proven in this run because the TB3/Nav2/SLAM launch PID had already exited.

## E5 explore_lite Frontier/Goal Flow

Created:

```text
/home/nuaa/ZHY/Ground_Explore_v4/config/explore_lite_ground_v4.yaml
```

Key parameters:

```text
use_sim_time=true
robot_base_frame=base_footprint
costmap_topic=/map
costmap_updates_topic=/map_updates
visualize=true
transform_tolerance=1.0
progress_timeout=60.0
```

`scripts/run_m_explore.sh` now uses `ros2 run ... --params-file` when this config exists, because upstream `explore.launch.py` does not accept `params_file`.

Live frontier/goal result in this run:

```text
explore_node=FAIL
frontier_generated=FAIL
explore_goal_sent=FAIL
explore_goal_accepted=FAIL
```

Reason: core TB3/Nav2/SLAM processes were not alive when validation ran.

## E6 Costmap Bounds

Current status:

```text
costmap_out_of_bounds_warning=YES
nav2_param_patch=NO
nav2_allow_unknown=NOT_CHECKED
```

No Nav2 parameter patch was applied because manual goal was not run against a live system. If the warning persists after restart and manual goal fails, next checks are global costmap bounds, `allow_unknown`, `track_unknown_space`, `robot_base_frame`, and `map -> odom -> base_footprint` TF.

## E7 300s Closure Validation

Created:

```text
/home/nuaa/ZHY/Ground_Explore_v4/scripts/run_explore_closure_validation_300s.sh
```

Current result:

```text
explore_closure_validation_300s=PARTIAL
root_cause=core processes or explore_lite package are not available in this run; start tb3_nav2_slam first and rerun validation.
```

## Source Patch Status

m_explore_patch=NO
nav2_param_patch=NO

No m-explore source code was modified in this round. The v4 source tree was populated from a local copy and built.

## Added/Modified Files

- `scripts/env_ground_explore.sh`
- `scripts/run_tb3_nav2_slam.sh`
- `scripts/run_m_explore.sh`
- `scripts/test_nav2_manual_goal.sh`
- `scripts/run_explore_closure_validation_300s.sh`
- `scripts/export_ground_debug_package.sh`
- `config/explore_lite_ground_v4.yaml`
- `reports/E0_current_runtime_audit.md`
- `reports/E1_explore_lite_build_source_fix.md`
- `reports/E2_env_source_and_path_fix.md`
- `reports/E3_tb3_startup_truthful_status_fix.md`
- `reports/E4_nav2_manual_goal_validation.md`
- `reports/E5_explore_lite_frontier_goal_validation.md`
- `reports/E6_costmap_bounds_diagnosis.md`
- `reports/E7_explore_closure_validation_300s.md`

## PASS / PARTIAL / FAIL

```text
Gazebo/TB3/Nav2/SLAM previous log core=PASS
current_launch_pid_alive=FAIL
explore_lite_build=PASS
explore_lite_pkg_visible=PASS
explore_lite_launch_visible=PASS
env_source_fix=PASS
gazebo_clean_model_path=PASS
nav2_manual_goal_result=FAIL
explore_frontier_goal_flow=FAIL
explore_closure_validation_300s=PARTIAL
costmap_out_of_bounds_warning=YES
```

## Current Critical Remaining Issue

The original explore_lite availability issue is fixed. The next blocker is that the current TB3/Nav2/SLAM launch process is no longer alive, so manual goal and explore goal closure must be rerun from a fresh startup. After restart, the first technical issue to inspect is whether the costmap bounds warning persists and prevents Nav2 planning.

## Three-Terminal Manual Run

Terminal 1:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/run_tb3_nav2_slam.sh
```

Terminal 2:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/test_nav2_manual_goal.sh
cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/run_m_explore.sh
```

Terminal 3:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/run_rviz.sh
```

Full closure validation:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/run_explore_closure_validation_300s.sh
```
