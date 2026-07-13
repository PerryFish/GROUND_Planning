# Planner Log Timing Analysis

Evidence timeline:

- process launch stage: 2026-07-12 22:44:02.381 +08:00
- first planner log and lifecycle-launched event: ROS time 1783867442.9999, approximately 22:44:03.000
- `Creating`: approximately 22:44:03.004
- single node query failure: 22:44:05.710
- cleanup SIGINT log: approximately 22:44:06.326

Approximate process-to-first-log latency is 0.62 seconds. Node discovery was sampled only once about 3.33 seconds after the launch-stage timestamp. The process was then terminated by cleanup about 3.95 seconds after launch.

Configure, active and action-ready events never occurred because the runner exited before issuing lifecycle transitions. Their latencies are `NOT_OBSERVED_DUE_TO_EARLY_GATE_EXIT`, not planner initialization measurements. Classification: `READINESS_GATE_TOO_EARLY` / `ROS_GRAPH_DISCOVERY_RACE`.
