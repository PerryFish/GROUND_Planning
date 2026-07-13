# P13N Latest Failure Inventory

Latest smoke: `reports/p13c_clean_full_pipeline/v6_p13c_smoke_20260712_224338_049246402_689595`.

- main flow rc: 45
- failed stage: `VERIFY_PLANNER_SERVER_ALIVE`
- prior class: `PROCESS_DIED_EARLY`
- planner child PID: 690998
- cleanup: targeted SIGINT followed by `CLEAN_EXIT`
- unexpected early exits: 0
- stale PIDs and PID command mismatches: 0

The single node-list snapshot contained only RViz nodes and missed `/p13c/planner_server`. Cleanup after this failure explains the subsequently empty external graph; that empty graph is not an additional startup blocker.
