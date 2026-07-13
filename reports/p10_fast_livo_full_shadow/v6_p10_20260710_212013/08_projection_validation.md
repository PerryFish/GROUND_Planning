# Projection Validation

Result: `PASS_WITH_WARNINGS`.

Because FAST-LIVO did not publish `/Laser_map`, P10 generated a validation-only 2D projection from real `/aft_mapped_to_init` and real `/cloud_registered` in the derived FAST-LIVO bag. The projection used ray tracing and relative-height filtering, not synthetic points or fake odometry.

Map metrics:
- topic used for planner: `/map` snapshot from `evidence/08_projection_map.yaml`.
- resolution_m: 0.25
- width: 216
- height: 222
- unknown_ratio: 0.868702035368702
- free_ratio: 0.09914080747414081
- occupied_ratio: 0.032157157157157154
- robot_free_component_cells: 4125
- robot_free_component_area_m2: 257.8125
- frontier_cell_count: 913
- clouds_used: 412
- ray_endpoints_used: 1249618

Planner candidate generation found only 5 valid A* goals under the spacing criteria, below the requested 10-goal target. This is a warning, not a synthetic workaround.
