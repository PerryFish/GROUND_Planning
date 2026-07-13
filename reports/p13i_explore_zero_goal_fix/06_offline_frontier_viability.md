# Offline frontier viability

The last `/map` frame from the latest evidence bag was deserialized with `rosbag2_py`. Robot-connected free space contains 6124 cells. There are 421 four-neighbor frontier cells, 37 eight-connected clusters, and 24 clusters meeting the unchanged 0.5 m threshold. The nearest frontier is approximately 3.96 m away.

This is branch A: valid frontiers exist. `min_frontier_size`, ray tracing, map semantics, and robot radius were not changed.

Evidence: `offline_frontier_audit.json` and `offline_frontier_clusters.csv`.

