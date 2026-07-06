# HOST Full Visual Explore Pipeline V2 Report

Generated: 2026-07-01

## Current RViz Symptom

Your latest screenshot means `/map` and the `map` fixed frame are now usable, but the robot body chain is not complete. RViz can draw the map because SLAM is publishing map data and `map -> odom` is available, while RobotModel/TF warnings for `base_footprint`, `base_link`, `base_scan`, camera frames, and wheel links mean the chain below odom is missing or broken.

The minimum blocker is therefore not map display anymore. It is the body TF path:

`map -> odom -> base_footprint -> base_link -> sensors/wheels`

If `odom -> base_footprint` is missing, Gazebo diff_drive odom TF or spawn/plugin startup is broken. If `base_footprint -> base_link` is missing, `robot_state_publisher`, `/robot_description`, `/joint_states`, or `/tf_static` is broken.

## Why Explore Does Not Move

Nav2 and explore_lite cannot safely plan and execute if the robot pose in `map` is not available. Even with a visible map, explore_lite needs frontiers in map frame and Nav2 needs a current robot pose from TF. Without `map -> base_footprint`, manual goals and exploration goals either fail, are rejected, or produce no valid motion.

## Why HOME Must Be Fixed

The old logs showed HOME had been redirected into the run log tree instead of the real user home. That pollutes ROS, Gazebo, RViz, cache, model, and log lookup paths. The host environment script now restores `HOME=/home/nuaa`, unsets inherited `ROS_HOME` and `ROS_LOG_DIR`, keeps GUI variables, and only lets runtime scripts set `ROS_LOG_DIR` inside the current run directory.

## Why Gazebo Port Conflict Must Be Fixed

`Unable to start server[bind: Address already in use]` means an old Gazebo master or `gzserver` is still bound to port `11345`. Starting a second server hides the real error and leaves ROS services split across processes. V2 first runs a scoped cleanup script, then checks port `11345`; fallback refuses to start another `gzserver` if the port is still occupied.

## What Pipeline V2 Adds

- `scripts/env_ground_explore_host_final.sh` restores real HOME and cleans A_DWA/ROS log pollution.
- `scripts/stop_ground_explore_host_processes.sh` safely stops only relevant Gazebo/RViz/Nav2/explore processes and checks port `11345`.
- `scripts/repair_tb3_body_tf_and_spawn.sh` diagnoses map-present/body-TF-missing cases and attempts robot_state_publisher repair or TB3 respawn without faking dynamic odom TF.
- `scripts/host_run_full_visual_explore_pipeline_v2.sh` runs official launch, automatic TF/spawn repair, split fallback, manual goal, explore_lite, final analysis, and package export.
- `scripts/analyze_host_full_pipeline_result_v2.sh` writes the single final summary.
- `scripts/export_host_full_visual_explore_package_v2.sh` exports logs, summaries, reports, scripts, config, and RViz files.

## User Output Needed

Run only:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/host_run_full_visual_explore_pipeline_v2.sh
```

After it finishes, first send:

`/home/nuaa/ZHY/Ground_Explore_v4/test-log/latest/HOST_FULL_PIPELINE_V2_FINAL_SUMMARY.md`

If that is not enough, send:

`/home/nuaa/ZHY/Ground_Explore_v4/latest_host_full_visual_explore_package_v2.tar.gz`

If it fails, the next round should focus only on `current_smallest_blocker` and `recommended_next_fix` in the final summary.
