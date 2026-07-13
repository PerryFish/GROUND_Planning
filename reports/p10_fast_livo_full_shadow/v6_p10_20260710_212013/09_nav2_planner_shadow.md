# Nav2 Planner Shadow

Result: `PASS_WITH_WARNINGS`.

Only planner chain was run. Controller server, BT navigator execution, velocity smoother, and real vehicle interfaces were not started.

Metrics:
- valid_goal_count: 5
- success_count: 5
- success_rate: 1.0
- median_latency_sec: 0.00811004638671875
- collision_path_count: INSUFFICIENT_EVIDENCE_PATH_POSES_NOT_RECORDED
- out_of_bounds_path_count: INSUFFICIENT_EVIDENCE_PATH_POSES_NOT_RECORDED
- nonzero_cmd_vel_count: 0

Warnings:
- Only 5 valid goals were available from the conservative connected-free-space candidate selector, below the requested 10 goals.
- Path poses were not persisted by the client, so full footprint collision proof is `INSUFFICIENT_EVIDENCE_PATH_POSES_NOT_RECORDED`.
- The passing configuration used `allow_unknown=true` and a reduced robot radius in the validation config; this is acceptable for shadow feasibility but not a real vehicle clearance proof.
