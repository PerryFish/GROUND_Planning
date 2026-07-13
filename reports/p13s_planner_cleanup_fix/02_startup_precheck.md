# Startup Precheck

`p13c_stale_planner_precheck` records exact planner processes and the current P13C graph before startup. It requires both:

- `remaining_planner_process_count=0`
- `remaining_p13c_node_count=0`

The clean smoke, P13C preflight, planner action probe, guard Navigate action probe and Guard-to-Planner contract probe use this shared check. A non-clean state returns nonzero with `BLOCKED_BY_STALE_PLANNER_PROCESS`. The check never kills by process name.
