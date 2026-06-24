# Ground Explore V1 Final Report

Generated: 2026-06-24T15:49:15+08:00

## Environment

- Workspace: `/home/nuaa/ZHY/Ground_Explore_v1`
- Ubuntu: `Ubuntu 22.04.5 LTS`
- ROS distro: `humble`
- m-explore commit: `326cf8a0b487c34246bb8f3326afbcd69576dc60`

## Deployment Status

- Source checkout: PASS
- Dependency install: PARTIAL because sudo is blocked by no-new-privileges, but `rosdep install` reported all required deps installed.
- Build: PASS for `explore_lite` fallback; full build was interrupted because `multirobot_map_merge` did not finish promptly and is not required for single-robot exploration.
- Smoke test: PASS.
- RViz visual: DISPLAY_LIMITATION due GLX context failure in this environment.

## Smoke Test Result Matrix

```text

colcon_build=PASS
nav2_launch=PASS
slam_map_topic=PASS
odom_topic=PASS
scan_topic=PASS
explore_node=PASS
frontier_topic=PASS
navigate_to_pose_action=PASS
cmd_vel_nonzero_seen=PASS
odom_moved_distance_m=0.317
odom_moved_distance_ge_0_3=PASS
map_received=PASS
smoke_test_180s=PASS

Finished: 2026-06-24T15:45:55+08:00

```

## Evidence Files

- `reports/G1_environment_audit.md`
- `reports/G2_source_checkout.md`
- `reports/G3_dependency_install.md`
- `reports/G4_colcon_build.md`
- `reports/G5_scripts.md`
- `reports/G6_smoke_test_180s.md`
- `reports/G7_rviz_visual_check.md`
- `reports/G8_issue_fix_log.md`
- `test-log/latest/smoke_test_180s_summary.md`
- `test-log/latest/topic_check.md`

## Manual Re-run

```bash
cd /home/nuaa/ZHY/Ground_Explore_v1 && bash scripts/run_tb3_nav2_slam.sh
cd /home/nuaa/ZHY/Ground_Explore_v1 && bash scripts/run_m_explore.sh
cd /home/nuaa/ZHY/Ground_Explore_v1 && bash scripts/run_rviz.sh
```
