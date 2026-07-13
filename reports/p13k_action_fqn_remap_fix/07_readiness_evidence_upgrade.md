# Readiness Evidence Upgrade

After planner activation the runner now records:

- `action_list_after_planner.txt`
- `global_compute_action_info.txt`
- `namespaced_compute_action_info.txt`
- `planner_node_info.txt`
- `planner_action_contract.env`

After guard startup it records the equivalent global and namespaced navigate action info, action list, guard node info and `navigate_action_contract.env`.

When global count is zero and namespaced count is positive, the precise class is `BLOCKED_BY_COMPUTE_ACTION_FQN_MISMATCH` or `BLOCKED_BY_NAVIGATE_ACTION_FQN_MISMATCH`. The gate is not relaxed to accept namespaced actions.
