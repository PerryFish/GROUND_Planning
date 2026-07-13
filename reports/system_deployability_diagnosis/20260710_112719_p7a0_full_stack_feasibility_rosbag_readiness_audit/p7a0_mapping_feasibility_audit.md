# P7A0 Mapping Feasibility Audit

| Item | Result |
|---|---|
| map_backend_name | octomap_style_voxel |
| backend_type | internal occupied-voxel/proxy backend |
| real_slam_backend | NO |
| occupancy_mapping | YES |
| free_space_mapping | PROXY |
| unknown_frontier_mapping | PROXY |
| loop_closure_supported | NO |
| map_pose_correction_supported | NO |
| map_save_load_supported | NO |
| dynamic_obstacle_handling | NO |
| real_sensor_noise_validated | NO |
| real_pointcloud_validated | PARTIAL: processed/global cloud bag only |

The backend subscribes to `/bimodal/points`, requires non-map-frame clouds to be transformed into the configured `map` frame using TF, then inserts finite XYZ samples into an `OrderedDict` voxel store. It publishes `/bimodal/map_3d`, `/bimodal/points_map_frame`, marker views and status. This is useful occupancy accumulation, not SLAM.

Semantic layers subscribe to map-frame cloud/map output and create occupied, known-free, unknown-boundary, frontier and explored proxy layers. Known-free uses reveal-origin/ray sampling and synthetic frustum samples; with the discovered real bag, previous P7A evidence showed `known_free_voxel_count_delta=0` and `frontier_count=0`.

Distinctions:

1. The project can accumulate PointCloud2 into a 3D occupied map when pose/frame is already solved.
2. It cannot simultaneously estimate pose and map as SLAM.
3. It can output proxy semantic layers for exploration planning, proven mainly in synthetic runtime.

Limitations: no probabilistic occupancy update, no real ray clearing from raw range model, no persistence, no loop-closure correction, no map deformation after pose correction, limited outlier/noise filtering, bounded FIFO voxel memory, and no dynamic object model.

mapping_feasibility=PASS_REAL_POINTCLOUD_WITH_EXTERNAL_LOCALIZATION

Caveat: the real-bag evidence is partial because the bag cloud appears already global/processed (`/mapping/global_cloud`) and contains no TF/static extrinsics.
