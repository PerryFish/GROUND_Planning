# P7A0 History Evidence Review

| Package | Exists | Proves | Does Not Prove |
|---|---:|---|---|
| latest_p6f3_map_semantic_alignment_diagnosis_only_package.tar.gz | YES | map/TF/marker alignment diagnosis, P6F2B runtime evidence, map/path/reveal observation in synthetic runtime | real sensor, real odometry, raw PointCloud2 transform chain, true SLAM |
| latest_p6f4a_map_frame_pointcloud_ingestion_package.tar.gz | YES | backend stores voxels in map frame, non-map-frame clouds require TF or are dropped, `non_map_frame_direct_insert_count=0` | external TF quality, real extrinsics, real bag replay |
| latest_p6f4b_pose_synchronized_reveal_package.tar.gz | YES | synthetic reveal driven by TF pose; pose to reveal to PointCloud2 to map growth loop | real localization, real sensor timing/noise, real occlusion |
| latest_p6f5_semantic_layers_package.tar.gz | YES | occupied, known-free proxy, unknown boundary, frontier and explored proxy layers in synthetic runtime | probabilistic ray clearing, true free-space evidence, large real scenes |
| latest_p6f5b_live_demo_startup_status_fix_package.tar.gz | YES | launch/status readiness fixes for semantic live demo | visual rendering or real data validity |
| latest_p6f6_visual_exploration_acceptance_review_package.tar.gz | YES | visual exploration acceptance artifacts and collision-safe synthetic behavior | DISPLAY/RViz human validation, real robot behavior |
| latest_p6f6b_display_rviz_presentation_package.tar.gz | YES | RViz preset files and display-oriented launch/report assets | actual RViz rendering on this host or Jetson |
| latest_p6f_jetson_on_device_package.tar.gz | YES | Map/Air/Ground build, isolated runtime, TF, semantic layers, collision-free synthetic active/executed paths, no real control topic, host deployment package | Jetson hardware runtime, RViz rendering, real sensor/odom/TF |
| latest_p7a_real_bag_mapping_planning_package.tar.gz | YES | a limited real-bag shadow run consumed `/mapping/global_cloud`, grew occupied voxels by 437, produced active/executed paths, collision_count=0 | complete TF/static extrinsics, raw sensor transform chain, frontier growth, long-duration exploration |

Synthetic evidence proves the integration logic can run end-to-end with fake pose, synthetic/virtual PointCloud2, proxy mapping, semantic layers, planners, mode selector and fake executor without publishing real control topics. It proves regression stability of the demo stack.

Real-data evidence is limited. The discovered real bags contain a processed/global cloud and odometry but no `/tf` or `/tf_static`; they last about 11.6 seconds and have only 23 PointCloud2 messages. The previous P7A package therefore proves only limited shadow ingestion and path publication, not full localization-map-exploration autonomy.

Deployment evidence is host-side and build/runtime oriented. P6F is PASS_PARTIAL only because Jetson hardware was unavailable. It does not demonstrate field deployment, thermal behavior, live sensor timing, hardware clocks, or controller safety.

Conclusions that cannot be extrapolated to a real environment: localization accuracy, SLAM consistency, loop closure, raw LiDAR/camera extrinsic correctness, dynamic obstacle behavior, controller tracking, emergency stop behavior, field robustness, and collision safety against real geometry.
