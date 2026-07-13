# Planner Relative Remap Fix

Planner launch now expands the shared arrays to:

```text
-r compute_path_to_pose:=/compute_path_to_pose
-r map:=/map
```

The node remains `/p13c/planner_server`. The target action remains the frozen global contract `/compute_path_to_pose`. The map change is evidence-driven by the prior `/p13c/map` subscription log. No planner parameters, Navfn plugin code, robot radius or `allow_unknown` setting changed.
