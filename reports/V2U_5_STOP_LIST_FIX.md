# V2U-5 Stop/List Fix

- Date: 2026-06-26
- Workspace: /home/nuaa/ZHY/Ground_Explore_v2

## Stop Script

- Reads only `runtime/restore_visual/owned_processes.tsv`
- Stops only owned PIDs/PGIDs
- Does not use global `pkill`

## List Script

- Reads only `runtime/restore_visual/owned_processes.tsv`
- Shows `name`, `pid`, `pgid`, `running`, `log`
