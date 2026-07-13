# Failure Classification

The full runner distinguishes missing/early/timeout bag, clock stall while bag is alive, insufficient localization, map/TF/costmap readiness, frontier/raw goal failures, Guard/planner/forwarded-path failures, unsafe cmd_vel, process exit and cleanup failure. Natural bag completion is never a clock-stall failure.
