# G6 Smoke Test 180s

Generated: 2026-06-24T15:49:15+08:00

## Command
```bash
cd /home/nuaa/ZHY/Ground_Explore_v1 && bash scripts/run_smoke_test_180s.sh
```

## Result Matrix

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

## Key Evidence

- Gazebo spawn: `SpawnEntity: Successfully spawned entity [turtlebot3_waffle]` in `test-log/latest/tb3_nav2_slam.log`.
- Diff drive plugin subscribed to `/cmd_vel` and published `/odom`.
- SLAM `/map` sampled with resolution 0.05 and dimensions 112x103 by the end of the run.
- `/explore/frontiers` appeared and sampled during smoke test.
- Nonzero `/cmd_vel` observed; final odom moved distance `0.317` m.
- Map unknown token count changed from 10258 early to 2963 near the end, indicating map coverage changed.
