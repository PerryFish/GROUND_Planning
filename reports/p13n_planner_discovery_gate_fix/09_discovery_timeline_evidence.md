# Discovery Timeline Evidence

Every run creates `planner_discovery_timeline.csv` with wall time, elapsed time, PID state, graph rc, node presence, lifecycle state, action count, observed node count and detail.

Every node attempt is saved as `planner_discovery_attempt_NNN.txt` plus stderr. Success snapshots include `planner_node_ready_final.txt`, `planner_lifecycle_active.txt`, and `planner_compute_action_ready.txt`. Failure hold snapshots include nodes, topics, actions and process table.
