# Shared Action Contract

`host_runtime/p13c/p13c_action_contract.sh` now exports defaults:

- `P13C_COMPUTE_ACTION=/p13c/compute_path_to_pose`
- `P13C_NAVIGATE_ACTION=/navigate_to_pose`

`p13c_validate_action_contract_values` rejects empty, relative or noncanonical overrides. Planner compute remaps are empty. Explore retains `navigate_to_pose:=/navigate_to_pose`; planner map retains `map:=/map`, justified by host evidence that the prior unmatched map source subscribed to `/p13c/map`.
