# P7A1 Existing P7A Tooling Audit

| Tool | Existing | Notes |
|---|---|---|
| scripts/p7a_discover_real_bags.sh | YES | Existing discovery tool; reusable for broad bag discovery. |
| scripts/p7a_real_bag_preflight.sh | YES | Existing preflight identifies PointCloud2/Odometry/TF topics but does not sample frame ids. |
| scripts/run_p7a_real_bag_shadow_mapping_planning.sh | YES | Existing shadow runner; uses map-side launch and can optionally allow static map->odom. |
| scripts/check_p7a_real_bag_shadow_status.sh | YES | Existing status checker; suitable baseline for P7A2. |
| scripts/run_p7a_real_bag_mapping_planning_validation.sh | YES | Existing validation runner from P7A. |
| real sensor bridge | YES | `real_sensor_pointcloud_bridge_node` exists; it filters/downsamples and preserves frame by default. |
| pose/odom adapter | NO | No dedicated PoseStamped/PoseWithCovarianceStamped to Odometry adapter found. |
| TF adapter | PARTIAL | `visual_tf_guard_node` exists but is demo/shadow oriented and publishes static map->odom identity by default; it is not a P7A1 policy-compliant TF adapter. |
| bag profile YAML | NO | No `config/real_bag_profiles` or P7A1 profile YAML found. |

existing_discovery_tool=YES
existing_preflight_tool=YES
existing_shadow_runner=YES
existing_pose_adapter=NO
existing_tf_adapter=PARTIAL
existing_bag_profiles=NO
reuse_plan=Reuse P7A discovery/preflight/status structure, but add P7A1 frame sampling, explicit bag profiles, a pose/odom adapter, and a strict TF adapter policy when the target project becomes writable. Current run is report/template only because 3DPlanner_FULL is read-only in the sandbox.
