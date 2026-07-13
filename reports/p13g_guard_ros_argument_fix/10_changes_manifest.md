# Changes manifest

- `host_runtime/p13/tools/p13_explore_goal_guard.py`: entrypoint-only ROS/application argv separation and shutdown lifecycle fix.
- `host_runtime/p13c/p13c_run_clean_smoke.sh`: ordered guard PID/node/action gates and node-stage snapshots.
- `host_runtime/p13c/p13c_runtime_gate.sh`: reusable node snapshot, node-ready, and action-ready helpers.
- `host_runtime/p13c/tests/test_p13_explore_goal_guard_args.py`: strict application/ROS argument and action-contract tests.
- `host_runtime/p13c/tests/p13c_guard_start_probe.sh`: owned-process host initialization probe.
- `reports/p13g_guard_ros_argument_fix/`: audit, evidence, and handoff reports.

No localization, map, planar TF, Nav2 planner, explore_lite, guard relocation, or collision-checking algorithm was changed.

