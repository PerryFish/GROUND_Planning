# V2U-0 Stop V2 Owned Only

- Date: 2026-06-26
- Workspace: /home/nuaa/ZHY/Ground_Explore_v2
- Scope: only `/home/nuaa/ZHY/Ground_Explore_v2/runtime/restore_visual/owned_processes.tsv`
- Global pkill used: NO
- /dev/shm global clean used: NO

## Action

Stopped only V2-owned processes recorded in the owned process file, then listed remaining owned entries.

## Result

- `tb3_nav2_slam` entry was no longer running at the time of listing.
- No global process cleanup was performed.
