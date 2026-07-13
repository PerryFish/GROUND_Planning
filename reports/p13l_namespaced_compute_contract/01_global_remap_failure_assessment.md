# Global Remap Failure Assessment

Both attempted source forms failed to produce a global planner action in this integration:

- `/p13c/compute_path_to_pose:=/compute_path_to_pose`
- `compute_path_to_pose:=/compute_path_to_pose`

The planner remained active and consistently exposed `/p13c/compute_path_to_pose`. The issue is therefore the imposed global contract, not Navfn or planner lifecycle. No relay, proxy or additional action server was added.

Old global compute references remaining after this change are limited to seven references in four legacy P13 files: `p13_run_raw_end_to_end.sh`, `p13_run_derived_online.sh`, `p13_run_explore_online_fix.sh`, and `p13_nav2_online_goal_client.py`. These are not sourced or executed by the P13C smoke/full/raw runners. Active P13C references to `/compute_path_to_pose` are alternative-state observations and duplicate detection only.
