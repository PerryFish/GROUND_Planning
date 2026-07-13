# Host Probe Instructions

Run the planner contract probe first:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping
bash host_runtime/p13k/p13k_planner_action_probe.sh
```

Then run the guard contract probe:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping
bash host_runtime/p13k/p13k_guard_navigate_action_probe.sh
```

Both probes refuse a residual P13C graph, send no goals, monitor cmd_vel and clean only manifest-owned processes.
