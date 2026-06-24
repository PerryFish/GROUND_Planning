# G5 Launch and Check Scripts

Generated: 2026-06-24T15:20:59+08:00

## Command Log

```bash
chmod +x scripts/*.sh
find scripts -maxdepth 1 -type f -name "*.sh" -print -exec ls -l {} \;
```

## Script Inventory

```text
-rwxrwxr-x 1 nuaa nuaa 1054 Jun 24 15:20 scripts/env_ground_explore.sh
-rwxrwxr-x 1 nuaa nuaa 1531 Jun 24 15:20 scripts/run_m_explore.sh
-rwxrwxr-x 1 nuaa nuaa 1667 Jun 24 15:20 scripts/check_ground_explore_topics.sh
-rwxrwxr-x 1 nuaa nuaa 484 Jun 24 15:20 scripts/run_tb3_nav2_slam.sh
-rwxrwxr-x 1 nuaa nuaa 672 Jun 24 15:20 scripts/run_rviz.sh
-rwxrwxr-x 1 nuaa nuaa 6869 Jun 24 15:20 scripts/run_smoke_test_180s.sh
scripts/check_ground_explore_topics.sh
scripts/env_ground_explore.sh
scripts/run_m_explore.sh
scripts/run_rviz.sh
scripts/run_smoke_test_180s.sh
scripts/run_tb3_nav2_slam.sh

```

## Safety Boundary

- Simulation only: Gazebo + TurtleBot3 + Nav2 + SLAM Toolbox + explore_lite.
- No real chassis controller is launched.
- No script publishes actuator/motor commands.
- `/cmd_vel` is sampled only as Nav2 output evidence.

## Frontiers Topic Note

Source code publishes relative topic `explore/frontiers`, which resolves to `/explore/frontiers` without a namespace. Status topic is `/explore/status`.
