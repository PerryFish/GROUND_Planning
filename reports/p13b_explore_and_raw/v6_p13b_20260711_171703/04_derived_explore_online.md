# Derived Explore Online

P13B generated `host_runtime/p13/p13_run_explore_online_fix.sh`. It fixes startup order and explore_lite parameters:

- waits for live `/map` and `map -> base_link`;
- starts and activates planner_server;
- waits for `/compute_path_to_pose`;
- starts safety guard;
- waits for `/navigate_to_pose`;
- starts explore_lite last with `costmap_topic:=/map`.

Full host command after smoke pass:

```bash
MODE=full RATE=0.5 bash host_runtime/p13/p13_run_explore_online_fix.sh
```
