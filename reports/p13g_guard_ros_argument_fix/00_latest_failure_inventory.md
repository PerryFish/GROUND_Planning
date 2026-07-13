# Latest failure inventory

The latest real host smoke is `/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping/reports/p13c_clean_full_pipeline/v6_p13c_smoke_20260712_153211_450752868_245711`.

Clock, map, planar TF, projector, recorder, bag playback, RViz, and planner startup passed. The first failure was `VERIFY_GOAL_GUARD_ALIVE`: PID 253744 exited with application code 2. `explore_goal_guard.log` shows argparse rejecting `--ros-args -r __ns:=/p13c -r __node:=explore_goal_guard -p use_sim_time:=true`.

The manifest proves that the runtime file was `/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping/host_runtime/p13/tools/p13_explore_goal_guard.py`. No alternate P13C, source-workspace, or installed copy exists.

