# 06 Projection Validation

status: PARTIAL

Route B generated a replay-only real-data compatibility map from real `/localization/pose` and real `/livox/lidar`.

Selected backend:

- `mapping_backend=REAL_BAG_POSE_CLOUD_COMPATIBILITY_BACKEND`
- clouds used: 100
- raw points seen: 2000160
- finite points used: 909504
- voxel_count: 238764
- bbox: x=61.799 m, y=109.551 m, z=50.783 m

2D map:

- resolution: 0.3
- width: 226
- height: 386
- unknown_ratio: 0.981453
- free_ratio: 0.006007
- occupied_ratio: 0.012541

Judgment: real 3D compatibility mapping is proven on a deterministic 100-cloud segment, but the 2D map is very sparse (`free_ratio≈0.006`) and not sufficient for robust Nav2 multi-goal planning.
