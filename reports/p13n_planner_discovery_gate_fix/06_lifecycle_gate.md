# Lifecycle Gate

After node discovery, the shared gate polls `ros2 lifecycle get /p13c/planner_server`. It records `NODE_DISCOVERED_NOT_CONFIGURED`, `NODE_INACTIVE`, or `LIFECYCLE_ACTIVE` and applies only the matching configure or activate transition.

Process identity is revalidated on every lifecycle iteration. A nonzero lifecycle query is `ROS_GRAPH_QUERY_FAILED`; an alive node that never becomes active is `PLANNER_LIFECYCLE_NOT_ACTIVE`.
