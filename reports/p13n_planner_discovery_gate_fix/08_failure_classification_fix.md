# Failure Classification Fix

- process absent, identity changed, zombie or fatal log: `PROCESS_DIED_EARLY`
- process alive but node not found within bound: `PLANNER_NODE_DISCOVERY_TIMEOUT`
- node found but lifecycle not active: `PLANNER_LIFECYCLE_NOT_ACTIVE`
- lifecycle active but compute action absent: `COMPUTE_ACTION_DISCOVERY_TIMEOUT`
- node/lifecycle/action graph CLI failure: `ROS_GRAPH_QUERY_FAILED`

Only true process failure increments `unexpected_early_exit_count`. Exit evidence now includes process alive, node found, lifecycle state, action count, graph rc and discovery elapsed time.
