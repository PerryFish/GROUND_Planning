# explore runtime parameter audit

Current source declares `planner_frequency`, `progress_timeout`, `visualize`, `min_frontier_size`, `costmap_topic`, `costmap_updates_topic`, and `robot_base_frame`. `global_frame` is not a declared parameter in this version; it is taken from the received OccupancyGrid frame.

The installed executable is a symlink to the matching build executable. `/map` and `/map_updates` are passed as absolute topics. A missing `/map_updates` publisher does not block the first full map: source waits on the full OccupancyGrid before creating the update subscription.

The explore timer is a wall timer. Simulated time is still used for TF/progress timestamps. The next run records all runtime parameter reads instead of assuming overrides succeeded.

