# TF Ownership

Dynamic TF source: `ground_tf_bridge_node` plus FAST-LIVO `/tf` replay.

Critical edges from the 0.5x full adapter bag:
- `map -> odom`: 4119
- `odom -> base_link`: 4119
- `base_link -> base_footprint`: 1

Metrics:
- global_to_robot_success_ratio: 1.0
- timestamp reverse total: 0
- duplicate critical transforms: 0

P11 primary validation did not use static `map -> base_link`.
