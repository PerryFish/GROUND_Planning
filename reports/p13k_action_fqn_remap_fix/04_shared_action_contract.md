# Shared Action Contract

`host_runtime/p13c/p13c_action_contract.sh` is the single contract source for smoke, full-derived and raw wrappers:

- `P13C_COMPUTE_ACTION=/compute_path_to_pose`
- `P13C_NAVIGATE_ACTION=/navigate_to_pose`
- planner source remap: relative `compute_path_to_pose`
- explore source remap: relative `navigate_to_pose`
- planner map source remap: relative `map`

The contract gate accepts only global server count 1, namespaced server count 0, and the expected server node. It returns 49 for a detected FQN mismatch and 48 for ordinary readiness timeout.
