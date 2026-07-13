# Planner Probe Update

`host_runtime/p13k/p13k_planner_action_probe.sh` now passes only when:

- namespaced compute server count is 1;
- server node is `/p13c/planner_server`;
- global compute server count is 0;
- planner lifecycle is active;
- nonzero cmd_vel count is 0.

Success output is `P13L_PLANNER_NAMESPACED_ACTION_PROBE=PASS`. The updated probe was not executed in Codex DDS.
