# Stage timeline fix

Each report now contains `evidence/stage_timeline.csv` with wall time, stage, result, PID, detail, and log path. The control flow records start/verify phases for monitor, bridge, projector, recorder, bag playback, Nav2, guard, explore, and RViz, plus clock, ground odom, planar TF, map, frontier, raw-goal, and forwarded-goal waits.

Fatal control-flow output includes `P13C_SMOKE_FAILED_STAGE`, `P13C_SMOKE_FAILURE_CLASS`, and `P13C_SMOKE_FAILURE_LOG`. Dry-run records the same control stages without starting processes or DDS probes.

