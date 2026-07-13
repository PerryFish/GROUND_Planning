# P13K Action Name Resolution Audit

Latest host smoke: `reports/p13c_clean_full_pipeline/v6_p13c_smoke_20260712_165253_720655929_449938`.

- Node namespace: `/p13c`
- Planner node FQN: `/p13c/planner_server`
- Nav2 planner relative action name: `compute_path_to_pose`
- Default resolved action FQN: `/p13c/compute_path_to_pose`
- Required contract FQN: `/compute_path_to_pose`
- Previous remap source: `/p13c/compute_path_to_pose`
- Correct remap source: `compute_path_to_pose`

The host observed zero servers on `/compute_path_to_pose` and one server, `/p13c/planner_server`, on `/p13c/compute_path_to_pose`. This directly proves the prior remap did not match the relative name used at action creation.
