# P12 Start Footprint Diagnosis

P12 does not modify the grid before evaluating start safety. P11's validator forced `grid[sy, sx] = 0`; P12 preserves the raw map.

Selected profile: `p12_raytrace_global_z`.

- Robot final pose: x=-0.708, y=1.637, z=-0.755
- Center cell state before modification: FREE
- 0.15 m footprint: FREE
- 0.20 m footprint: FREE
- 0.25 m footprint: FREE
- 0.30 m footprint: FREE
- 0.35 m footprint: FREE
- Nearest obstacle distance: 0.721 m
- Nearest unknown distance: 3.493 m
- Configuration-space component: 4865 cells, 194.60 m²
- Configuration-space diameter: 32.26 m

Start failure class: NONE_FOR_SELECTED_PROFILE.

Local point statistics are saved in `evidence/02_start_local_cloud_statistics.csv`. The selected ray-tracing profile applies self filtering, height classification, and footprint clearing before evaluation.
