# Existing ground_3d_projection Audit

Source: `merge_mapping_ws/src/ground_3d_projection/ground_3d_projection/ground_3d_projection_node.py`.

Findings:

- Inputs: `/bimodal/map_3d/local_registered`, `/bimodal/map_3d/pointcloud`, `/ground/odom`.
- Outputs: `/map`, `/ground/map_2d`, `/ground/projection_status`.
- Ray tracing: partial, only for local registered obstacle points from current robot pose to endpoint.
- Free generation: raycast cells and robot footprint clearing.
- Occupied generation: global/local points inside fixed `obstacle_z_min..obstacle_z_max`.
- Unknown retention: unknown initialized and preserved outside observed cells.
- QoS: plain publisher depth 1, not explicit RELIABLE + TRANSIENT_LOCAL.
- Time: map/status stamps use `self.get_clock().now()`, which in P11 behaved as wall time because use_sim_time was not enforced.
- Bounds: fixed 50 m x 50 m, origin (-25, -25). P12 selected bounds from trajectory plus ray range margin instead.
- Self filter: no explicit vehicle envelope except footprint clearing around odom.
- Log odds/min observations: absent.

Conclusion: existing projection has useful pieces but does not satisfy P12 canonical map contract without time/QoS/bounds and inverse sensor model corrections.
