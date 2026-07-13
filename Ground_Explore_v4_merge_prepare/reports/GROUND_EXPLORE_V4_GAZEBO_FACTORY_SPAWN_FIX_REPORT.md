# GROUND_EXPLORE_V4 Gazebo Factory / Spawn Fix Report

Generated: 2026-06-30T16:49:00+08:00

## 1. Current Problem

Gazebo can appear to open, but planning does not execute because the ROS side of Gazebo factory is not guaranteed. The hard gate for TurtleBot3 spawn is `/gazebo` plus `/spawn_entity`; without that, `/scan`, `/odom`, `/joint_states`, `/tf`, SLAM, Nav2, RViz RobotModel, manual goal, and explore are all downstream failures.

## 2. A0 Gazebo ROS Plugin Environment Audit

- `gazebo_ros_pkg=PASS`
- `libgazebo_ros_init_exists=PASS`
- `libgazebo_ros_factory_exists=PASS`
- `world_only_model_exists=PASS`
- `waffle_model_exists=PASS`
- Before the fix, `GAZEBO_PLUGIN_PATH` did not explicitly include `/opt/ros/humble/lib`.
- `LD_LIBRARY_PATH` already contained `/opt/ros/humble/lib`.
- No `/home/nuaa/ZHY/A_DWA` pollution was detected in the audited host visual environment.
- FastDDS UDP-only XML was not enabled by default.

## 3. A1 Host Visual Env Plugin Path Fix

Updated:

`/home/nuaa/ZHY/Ground_Explore_v4/scripts/env_ground_explore_host_visual_v2.sh`

The script now explicitly exports:

- `GAZEBO_PLUGIN_PATH=/opt/ros/humble/lib:...`
- `LD_LIBRARY_PATH=/opt/ros/humble/lib:...`
- `GAZEBO_RESOURCE_PATH=/usr/share/gazebo-11:/opt/ros/humble/share:...`

It still preserves real `HOME`, `DISPLAY`, `XAUTHORITY`, and `XDG_RUNTIME_DIR`, and it still does not enable FastDDS UDP-only XML unless explicitly requested.

## 4. A2 Minimal Gazebo ROS Factory Probe

Created:

`/home/nuaa/ZHY/Ground_Explore_v4/scripts/probe_gazebo_ros_factory_v4.sh`

Observed in the Codex sandbox:

- `gazebo_factory_probe_v4=FAIL`
- `gzserver_alive=FAIL`
- `gazebo_node=FAIL`
- `spawn_entity_service=FAIL`
- `delete_entity_service=FAIL`
- `clock_topic=FAIL`
- `getifaddrs_error=YES`
- `fastdds_shm_error=NO`

The failure log contains `getifaddres: Operation not permitted`, which is a sandbox network namespace limitation. This result should be rechecked in the host Ubuntu GUI terminal.

## 5. A3 Factory Variants

Created:

`/home/nuaa/ZHY/Ground_Explore_v4/scripts/probe_gazebo_factory_variants_v4.sh`

Observed in the Codex sandbox:

- `variant_1_gzserver_plugins=FAIL`
- `variant_2_gazebo_plugins=FAIL`
- `variant_3_gazebo_ros_launch=FAIL`
- `best_factory_variant=NONE`

All variants hit the same Gazebo local interface discovery error in this sandbox.

## 6. A4 TurtleBot3 Spawn

Created:

`/home/nuaa/ZHY/Ground_Explore_v4/scripts/probe_spawn_tb3_v4.sh`

Not executed because `/spawn_entity` did not pass. This is intentional: Stage C must not run until Stage A factory is real.

## 7. A5 Staged Core Stage A/C Fix

Updated:

`/home/nuaa/ZHY/Ground_Explore_v4/scripts/run_tb3_staged_visual_core_v3.sh`

Fixes:

- `gzclient` is no longer a hard Stage A failure.
- Stage A hard pass is `gzserver + /gazebo + /spawn_entity + /clock`.
- `gazebo_gui_optional=PASS/FAIL` records GUI client status separately.
- If factory is available but GUI client fails, Stage A reports `PASS_HEADLESS_FACTORY`.
- Stage C records `stage_C_spawn_method` and `spawn_success`.
- If Stage A or Stage C fails, SLAM/Nav2 are not started.

## 8. A6 Quick Validation

Observed in the Codex sandbox:

- `staged_visual_core_v3=FAIL`
- `failed_stage=A`
- Stage B/C/D/E were not allowed to become usable because Stage A factory failed.

The updated logic is correct: it stops before spawn/SLAM/Nav2 when `/spawn_entity` is absent.

## 9. Whether /spawn_entity Was Solved

Not validated as solved in the Codex sandbox. The environment fix for plugin discovery is in place, but the local execution environment prevents Gazebo from obtaining local interface addresses.

## 10. Whether TurtleBot3 Spawn Was Solved

Not run yet. It is gated on `/spawn_entity=PASS`.

## 11. Whether /scan, /odom, /tf Were Solved

Not run yet. These require successful TurtleBot3 spawn.

## 12. Whether RViz / Manual Goal / Explore Are Allowed

Not yet. The next allowed step is Stage A factory validation in a host Ubuntu GUI terminal. RViz, manual goal, and explore remain blocked until Stage A and Stage C pass.

## 13. Current Minimal Open Issue

Current smallest unresolved gate:

`gzserver must expose /gazebo, /spawn_entity, /delete_entity, and /clock in the host terminal.`

## 14. Recommended Next Step

Run this in the host Ubuntu GUI terminal, not inside the Codex sandbox:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4
bash scripts/probe_gazebo_ros_factory_v4.sh
cat test-log/latest/gazebo_factory_probe_v4_summary.md
```

If `spawn_entity_service=PASS`, then run:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4
bash scripts/probe_spawn_tb3_v4.sh
cat test-log/latest/spawn_tb3_v4_summary.md
```

If spawn also passes, run:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4
bash scripts/run_tb3_staged_visual_core_v3.sh
cat test-log/latest/tb3_staged_visual_core_v3_summary.md
```

Do not run RViz/manual goal/explore until staged core reaches SLAM/Nav2 readiness.
