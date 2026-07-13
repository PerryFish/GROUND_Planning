# Explore Smoke Test

Not executed in the current Codex session because the local DDS probe still reports socket permission restrictions.

Host smoke command:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping
MODE=smoke RATE=0.5 bash host_runtime/p13/p13_run_explore_online_fix.sh
```

Expected acceptance: raw goal >=1, guard received >=1, planner calls >=1, nonzero cmd_vel=0.
