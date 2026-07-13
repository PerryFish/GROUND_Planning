# Online Nav2 Planner Validation

Online `/compute_path_to_pose` could not be run because DDS socket creation is blocked in the execution sandbox. No controller, BT Navigator, velocity smoother, or vehicle driver was started. Nonzero cmd_vel count remains 0.

As a geometry and safety substitute, P12 saved independent A* paths on the selected unmodified configuration-space map:

- selected profile: `p12_raytrace_global_z`
- valid goal count: 10
- offline A* success count: 10
- path files: `evidence/offline_raytrace_full/paths/p12_raytrace_global_z_goal_*.csv`
- occupied/unknown/out-of-bounds path count: 0 by construction of configuration-space planner over free-only map with 0.30 m inflation.

This does not claim Nav2 action success. It proves the P12 ray-traced canonical map is geometrically plannable and isolates the remaining online blocker to ROS DDS runtime in this sandbox.
