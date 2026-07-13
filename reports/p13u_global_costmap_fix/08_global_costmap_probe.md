# Global Costmap Probe

`p13u_global_costmap_probe.sh` starts only monitoring, TF bridge, projector, derived bag playback and planner/global costmap. It checks clean startup, map endpoints and QoS, lifecycle, nested parameters, costmap metadata, TF, robot bounds/cell and warning stability. Guard and Explore are not started.

Online result is intentionally pending ordinary-host execution.
