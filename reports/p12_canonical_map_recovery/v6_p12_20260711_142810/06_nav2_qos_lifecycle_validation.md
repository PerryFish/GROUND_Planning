# Nav2 QoS And Lifecycle Validation

P12 fixed the intended `/map` publisher QoS in `p12_ground_raytrace_projector` to RELIABLE + TRANSIENT_LOCAL + KEEP_LAST depth 1. P12 Nav2 params are stored in `validation_config/p12_nav2_safe_planner_params.yaml` and include `allow_unknown=false`, `robot_radius=0.30`, `static_layer`, and `inflation_layer`.

Online ROS validation was attempted but blocked by the current execution sandbox: FastDDS failed to create UDP sockets (`Operation not permitted`). Because DDS discovery/transport was unavailable, `ros2 param get`, `ros2 topic info`, live Nav2 lifecycle transitions, and `/compute_path_to_pose` action could not be completed in this environment.

The intended readiness order is documented in `reproduction_scripts/run_p12_nav2_readiness_order.sh`: start live data chain, wait for `/clock`, wait for live `/map`, wait for map->base_link, verify 0.30 m footprint, then configure and activate planner.

Result: NAV2_RUNTIME_FAILURE is separated from MAP_GEOMETRY_FAILURE. The map geometry is fixed offline; online Nav2 is NOT_RUN_BLOCKED_BY_DDS_SOCKET_PERMISSION in this tool sandbox.
