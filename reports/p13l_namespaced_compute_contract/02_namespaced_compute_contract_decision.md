# Namespaced Compute Contract Decision

Decision: `ADOPT_NATIVE_NAMESPACED_COMPUTE_ACTION`.

The frozen chain is:

```text
explore_lite
  -> /navigate_to_pose
  -> /p13c/explore_goal_guard
  -> /p13c/compute_path_to_pose
  -> /p13c/planner_server
```

Canonical compute action: `/p13c/compute_path_to_pose`. Canonical navigate action: `/navigate_to_pose`. This is a ROS naming contract change only.
