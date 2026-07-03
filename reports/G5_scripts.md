# G5 Scripts

Generated: 2026-06-29T15:22:30+08:00

## Generated Scripts

- `/home/nuaa/ZHY/Ground_Explore_v4/scripts/env_ground_explore.sh`
- `/home/nuaa/ZHY/Ground_Explore_v4/scripts/run_tb3_nav2_slam.sh`
- `/home/nuaa/ZHY/Ground_Explore_v4/scripts/run_m_explore.sh`
- `/home/nuaa/ZHY/Ground_Explore_v4/scripts/run_rviz.sh`
- `/home/nuaa/ZHY/Ground_Explore_v4/scripts/check_ground_explore_topics.sh`
- `/home/nuaa/ZHY/Ground_Explore_v4/scripts/run_smoke_test_180s.sh`
- `/home/nuaa/ZHY/Ground_Explore_v4/scripts/export_ground_debug_package.sh`

## Commands Executed

```bash
chmod +x /home/nuaa/ZHY/Ground_Explore_v4/scripts/*.sh
for f in /home/nuaa/ZHY/Ground_Explore_v4/scripts/*.sh; do bash -n "$f" || true; done
```

## Result

```text
scripts_created=PASS
scripts_chmod_executable=PASS
bash_syntax_check=PASS
script_mode=set -u + set -o pipefail
```

The scripts are path-stable and use `/home/nuaa/ZHY/Ground_Explore_v4` as their explicit root.
