# Node stage snapshots

Successful readiness stages save complete ROS node lists to:

- `evidence/nodes_after_tf_bridge.txt`
- `evidence/nodes_after_projector.txt`
- `evidence/nodes_after_planner.txt`
- `evidence/nodes_after_guard.txt`
- `evidence/nodes_after_explore.txt`

ROS CLI errors are retained as failures rather than converted to empty snapshots.

