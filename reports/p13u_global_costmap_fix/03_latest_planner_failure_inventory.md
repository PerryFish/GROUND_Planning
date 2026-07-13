# Latest Planner Failure Inventory

The latest valid smoke produced 22 raw goals, 22 Guard receives and 10 planner calls, but zero planner successes and zero forwarded goals. Results were seven empty paths and three timeouts.

Planner logs repeatedly reported no StaticLayer map and robot outside the costmap while `/map`, odometry, TF, clock, frontiers and raw goals continued. The first functional blocker is the global-costmap map contract.
