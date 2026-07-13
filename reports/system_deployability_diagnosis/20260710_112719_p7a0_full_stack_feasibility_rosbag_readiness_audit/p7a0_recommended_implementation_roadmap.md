# P7A0 Recommended Implementation Roadmap

Phase 1: P7A real bag preflight and shadow mapping. Use a qualified bag with PointCloud2, odom/pose, `/tf`, `/tf_static`, valid frames, and enough duration.

Phase 2: P7A real bag TF/topic adapter fix. Add explicit remaps/adapters for pose-to-odom, odom-to-TF, and sensor frame normalization as needed. Do not silently invent map->odom.

Phase 3: P7B real live PointCloud2 plus real odom/TF shadow test. Run without publishing real control topics; validate bridge, backend, semantics, planner output and safety status.

Phase 4: P7C localization source integration and health monitoring. Integrate FAST-LIVO/LIO-SAM/VIO/GNSS/INS or robot odometry stack, expose covariance/health/loss response.

Phase 5: P7D real map semantic validation and planner tuning. Validate ray clearing/free/frontier behavior, map bounds, memory, dynamic object policy, and planner scoring on real scenes.

Phase 6: P8A control interface dry-run, not connected to motors or FCU. Add controller adapter, action/service feedback, command timeout, E-stop, watchdog and no-motion simulator tests.

Phase 7: P8B low-speed supervised closed-loop test. Use controlled area, manual takeover, geofence and limited speed.

Phase 8: P8C safety/recovery/long-run acceptance. Prove recovery, localization loss response, sensor loss response, thermal/network stability and repeatability.

Do not jump directly to high-speed real closed-loop operation.
