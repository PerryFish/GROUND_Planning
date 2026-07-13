# Selected Canonical Map

Canonical backend for P12: `p12_ground_raytrace_projector` / offline equivalent for this run.

Canonical topic intended online: `/map`.

QoS intended online: RELIABLE, TRANSIENT_LOCAL, KEEP_LAST depth 1.

Selected profile: `p12_raytrace_global_z`.

Map bounds are derived from FAST-LIVO odometry bbox plus max ray range margin, not the P11 fixed 50 m square. Selected origin and size:

- origin: (-28.8, -28.8)
- width/height: 270 x 278 cells
- resolution: 0.2 m

Map images are saved in `evidence/offline_raytrace_full/*_map.png`.
