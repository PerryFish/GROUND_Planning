# Changes manifest

- `host_runtime/p13c/tools/p13c_planar_tf_bridge.py` - runtime initialization fix; SHA-256 `f28f3b9a5e4fa64af0a6df45efdec9c26ddff9b689e0de539c7f073cedad9b8f`.
- `host_runtime/p13c/p13c_run_clean_smoke.sh` - unique reports, stage timeline integration, per-role liveness gates, explicit failure output, optional RViz tracking.
- `host_runtime/p13c/p13c_process_manager.sh` - exit-code capture, deepest-child ownership, split process metrics, RViz cleanup order.
- `host_runtime/p13c/p13c_runtime_gate.sh` - unique allocation, timeline, and liveness helpers.
- `host_runtime/p13c/tests/test_p13c_planar_tf_bridge_unit.py` - 3 no-DDS tests.
- `host_runtime/p13c/tests/test_p13c_runtime_gate.sh` - 5 process/report mock tests.

No FAST-LIVO, map algorithm, planar TF algorithm, Nav2 algorithm/parameters, explore algorithm, goal guard, robot geometry, or ROS topic/action contract was changed.

