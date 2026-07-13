# Final P12 Assessment

P12 split P11 `BLOCKED_BY_INVALID_CANONICAL_MAP` into concrete causes. P11 did mix wall time and bag time, used an invalid duration coverage metric, replayed `/map` to Nav2 at 20x, had `/map` QoS incompatibility, activated planner before map/TF readiness, and modified the offline start cell before validation.

P12 fixes implemented:

- Header-time accumulator: created `p12_registered_cloud_accumulator`; map stamp comes from latest input cloud header.
- Ray-tracing canonical map: created `p12_ground_raytrace_projector`; uses true per-frame cloud endpoints and odom sensor origin, self filtering, height classification, ray tracing, minimum observations, and footprint clearing.
- QoS: live `/map` publisher code uses RELIABLE + TRANSIENT_LOCAL + KEEP_LAST depth 1.
- Validator: created map probe/offline validator that does not force the robot cell free.
- Nav2 params: `allow_unknown=false`, `robot_radius=0.30`, `static_layer + inflation_layer`, `use_sim_time=true`.

Full derived bag offline validation over real FAST-LIVO outputs:

- cloud count: 4119
- odom count: 4119
- header duration: 411.787 s
- expected 1 Hz map count by header time: 412
- selected profile: p12_raytrace_global_z
- map size: 270 x 278 at 0.2 m
- unknown/free/occupied ratios: 0.882707 / 0.098161 / 0.019131
- robot center state: FREE
- 0.30 m footprint state: FREE
- configuration-space area: 194.60 m²
- frontier cells: 709
- A* safe goals on configuration space: 10/10

Online ROS validation status:

The current execution sandbox blocks DDS socket creation (`FastDDS UDPv4Transport Error creating socket: Operation not permitted`). P12 online smoke attempts started the nodes but no ROS graph communication was possible. Therefore online Nav2 `/compute_path_to_pose`, online explore guarded shadow, and raw bag end-to-end are not claimed as passed.

Overall result: PARTIAL_CANONICAL_MAP_FIXED_NAV2_RUNTIME_BLOCKED.

Next stage: rerun the P12 online scripts on the target Ubuntu/ROS host with DDS socket permissions enabled, then execute Nav2 action and explore guarded shadow using the already created P12 live projector and readiness order.
