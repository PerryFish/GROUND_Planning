# P7A0 Real Rosbag Test Procedure

Stage 1: Bag info

```bash
ros2 bag info <bag_path>
```

Stage 2: Bag preflight

```bash
cd /home/nuaa/ZHY/3DPlanner_FULL
P7A_BAG_PATH=<bag_path> ./scripts/p7a_real_bag_preflight.sh
```

The script exists in the current branch. Equivalent manual checks are `ros2 bag info`, topic type inspection, PointCloud2/Odometry/TF presence, and frame contract review.

Stage 3: Play bag alone and inspect topics

```bash
ros2 bag play <bag_path> --clock
ros2 topic list -t
ros2 topic hz <pointcloud_topic>
ros2 topic echo <pointcloud_topic> --once
ros2 topic echo <odom_topic> --once
ros2 topic info /tf -v
ros2 topic info /tf_static -v
ros2 run tf2_ros tf2_echo <target_frame> <base_frame>
ros2 run tf2_ros tf2_echo <base_frame> <sensor_frame>
```

Stage 4: PointCloud2 bridge shadow test

Verify `/bimodal/points`, `/bimodal/points_map_frame`, `transform_fail_count`, `dropped_cloud_count`, `direct_map_frame_cloud_count`, and `transformed_cloud_count`.

Stage 5: Mapping shadow test

Verify `/bimodal/map_3d`, occupied growth, known-free growth, map bounds, frame consistency, and map metrics.

Stage 6: Planning/exploration shadow test

Verify frontier, selected goal, active path, collision status, and that no real control topic is published.

Stage 7: Reports and playback checks

Record map growth, semantic counts, TF failures, path counts, collision count, CPU/memory, and no-real-control safety.

Do not play real bags automatically in P7A0 unless `P7A0_ALLOW_BAG_PLAY=1` is explicitly set.


## Bag Compatibility Cases

CASE_A PointCloud2 + /tf + /tf_static + /odom: full P7A shadow test possible.
CASE_B PointCloud2 + odom but missing map->odom: use `target_frame=odom_shadow` or explicit static map->odom identity only when declared.
CASE_C PointCloud2 + pose but no Odometry: add pose_to_odom or pose_to_TF adapter.
CASE_D only registered cloud such as `/cloud_registered`: confirm frame; usable for map/odom-frame mapping, not raw transform validation.
CASE_E only accumulated `/Laser_map`: not valid realtime mapping input; visualization/reference only.
CASE_F PointCloud2 only: cannot spatially consistent mobile mapping/exploration; add localization.
CASE_G odom/TF only: cannot do 3D mapping/frontier exploration.
CASE_H PointCloud2 frame and TF chain mismatch: backend must reject/drop; fix frame/extrinsic.
