# Nested Costmap Parameter Tree

The P13U parameters use exact FQN keys for `/p13c/planner_server` and `/p13c/global_costmap/global_costmap`. The old top-level `map` remap was removed because it did not control the nested StaticLayer subscription.

Resolution, robot radius, track-unknown behavior, Navfn tolerance and allow-unknown remain unchanged.
