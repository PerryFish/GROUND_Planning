# V7-0 V6 Failure Audit

Generated: 2026-07-01

v6_interrupted=YES
v6_spawn_evidence=PASS
v6_scan_topic=PASS
v6_odom_topic=PASS
v6_map_topic=PASS
v6_nav2_lifecycle_active=PASS
v6_tf_failure=YES
v6_selected_robot_base_frame=NONE
v6_pose_stability=UNKNOWN
v6_default_pose_was_0_0_0_05=YES
next_strategy=OFFICIAL_SAFE_POSE_TF_V7

The v6 summary shows that TurtleBot3 runtime topics existed: robot_description, joint_states, scan, odom, map, Nav2 lifecycle, and NavigateToPose all reached PASS. The failure is therefore not a complete spawn/runtime failure. The blocking point is TF discovery: selected_robot_base_frame=NONE, odom->base is FAIL, map->odom is FAIL, and map->base is FAIL. The user also visually observed robot flipping, while the script could not read numeric roll/pitch and therefore reported pose_stability=UNKNOWN.
