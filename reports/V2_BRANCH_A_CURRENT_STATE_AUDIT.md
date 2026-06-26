# V2 Branch A Current State Audit

- Date: 2026-06-26
- Workspace: /home/nuaa/ZHY/Ground_Explore_v2

## Git State

- Remote: `https://github.com/PerryFish/GROUND_Planning.git`
- Current branch: detached HEAD
- Current commit: `094be249c237d6f38bca9fc0c2d04800f68696bf`

## Notable Files Present

- `run_v2_restore_visual_nokill.sh`
- `stop_v2_restore_visual_owned.sh`
- `list_v2_restore_visual_owned.sh`
- `rviz/v2_restore_minimal_map_robot_scan.rviz`
- `scripts/check_v2_rviz_gui_env.sh`
- `runtime/restore_visual/owned_processes.tsv`
- `test-log/v2_restore_20260626_101101/*`

## Current Launch Command

```bash
cd /home/nuaa/ZHY/Ground_Explore_v2
GROUND_EXPLORE_ROS_DOMAIN_ID=118 GROUND_EXPLORE_GAZEBO_MASTER_URI=http://127.0.0.1:11520 bash run_v2_restore_visual_nokill.sh
```

## Risk Scan

- Build/install/log/runtime directories exist and can grow large.
- `test-log/` contains timestamped logs from prior runs.
- `runtime/restore_visual/` contains runtime state and logs.
- No obvious token/secret files were found in the inspected top-level listing.

## Notes

- The repository is not on a named branch yet because the Git refs area is currently refusing branch creation writes in this environment.
