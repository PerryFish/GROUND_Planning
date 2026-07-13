# Graph Convergence False Failure

The previous return code 71 came from observing DDS graph entries immediately after all owned PIDs had disappeared. Cleanup now waits up to 60 wall seconds, polls every two seconds with `ROS2CLI_DISABLE_DAEMON=1`, and writes `planner_graph_cleanup_timeline.csv`.

Converged forced cleanup returns 70 with `CLEAN_FORCED_SIGKILL_GRAPH_CONVERGED`. Live owned processes return 71. A graph ghost persisting for the full timeout returns 72.
