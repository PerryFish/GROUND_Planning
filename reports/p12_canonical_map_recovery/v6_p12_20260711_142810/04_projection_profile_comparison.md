# Projection Profile Comparison

P12 compared P11 baseline evidence with three bounded P12 ray-tracing profiles. Full metrics are in `evidence/offline_raytrace_full/04_projection_profile_metrics.csv`.

Selected profile: `p12_raytrace_global_z`. Selection reason: valid 0.30 m footprint, configuration-space area above 30 m², at least 10 same-component safe goal candidates, non-empty obstacle structure, and retained unknown space.

Selected metrics:

- resolution: 0.2 m
- size: 270 x 278
- unknown/free/occupied: 0.882707 / 0.098161 / 0.019131
- configuration component: 4865 cells, 194.60 m²
- frontier cells: 709
- raytraced frames: 4119
- ground/obstacle/ignored points: 327623 / 974295 / 4852751
- sync drop count: 0
- max odom-cloud sync error: 0.027691 s

P11 baseline had 14 candidates and only 1 offline A* success after a flawed start-cell modification. P12 selected map produced 10 A* path files from unmodified configuration space.
