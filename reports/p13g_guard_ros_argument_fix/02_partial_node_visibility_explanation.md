# Partial node visibility explanation

The host monitor could not observe all five expected P13C nodes because the guard's argparse exited with rc 2, explore_lite had not yet started, and the main script immediately entered owned-process cleanup. Planner, projector, and TF bridge were then stopped with SIGINT. A manual node-list observation during that short transition can therefore show only a subset.

The smoke runner now saves deterministic snapshots after TF bridge, projector, planner, guard, and explore readiness instead of depending on a human `watch` sampling at the right instant.

