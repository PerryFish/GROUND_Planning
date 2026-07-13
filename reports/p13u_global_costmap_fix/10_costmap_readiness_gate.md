# Costmap Readiness Gate

Clean smoke now enters `WAIT_GLOBAL_COSTMAP_READY` after Planner action readiness and before diagnostic compute, Guard or Explore. The 45-second wall-clock gate requires map reception, compatible QoS, non-empty 0.20 m costmap in `map`, TF, robot inside bounds and a non-lethal robot cell.
