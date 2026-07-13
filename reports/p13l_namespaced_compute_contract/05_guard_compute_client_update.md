# Guard Compute Client Update

The clean runner and probes now launch the guard with:

```text
--navigate-action /navigate_to_pose
--compute-action /p13c/compute_path_to_pose
```

The guard parser default was aligned to the namespaced compute contract. ROS argument separation, `rclpy.init`, node namespace/name, relocation and collision code were not changed.
