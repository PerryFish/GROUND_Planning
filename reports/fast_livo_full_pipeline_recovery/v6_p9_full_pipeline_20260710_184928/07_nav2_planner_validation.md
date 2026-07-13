# 07 Nav2 Planner Validation

status: BLOCKED_BY_INVALID_2D_MAP

Nav2 planner-only was not run because P9F did not produce a sufficiently usable OccupancyGrid/TF closure. The route B map is a sparse real-data partial map with very low free-cell ratio and no live TF publication.

No controller, BT navigator, velocity smoother, or real base driver was started. `planner_nonzero_cmd_vel_count=0`.
