# TF Contract

Result: `PASS_WITH_WARNINGS`.

Frames used in P10 shadow validation:
- global frame: `map`
- odom frame: adapter/FAST-LIVO derived odometry frame as recorded; planner static-map shadow used `map`
- robot frame: `base_link`
- FAST-LIVO registered cloud frame sampled: `['camera_init']`

Evidence:
- FAST-LIVO derived bag includes `/tf` count 4119.
- Adapter bag includes `/tf` count 8745 and `/tf_static` count 1.
- Nav2 and explore shadow used isolated static `map -> base_link` transform for snapshot-map planner/explore validation.

Warnings:
- Full dynamic TF closure over the entire replay was not exhaustively checked with path collision recording.
- Sandbox FastDDS interface warnings appeared in logs but did not prevent planner-only execution.
