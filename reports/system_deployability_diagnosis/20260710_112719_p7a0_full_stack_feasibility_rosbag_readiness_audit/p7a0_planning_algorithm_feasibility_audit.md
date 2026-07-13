# P7A0 Planning Algorithm Feasibility Audit

| Question | Result |
|---|---|
| air_planner_type | FUEL-inspired wrapper / `fuel_style_v0`, implemented in Python node named `air_exploration_stub_node` |
| ground_planner_type | TARE-style / 3D frontier wrapper `ground_3d_frontier_v0` |
| full_upstream_fuel_integrated | NO |
| full_upstream_tare_integrated | NO |
| frontier_based_exploration | PARTIAL |
| collision_safe_path | YES in synthetic and limited P7A shadow evidence; real geometry not fully validated |
| path_is_geometric_or_trajectory | geometric `nav_msgs/Path`, not time-parameterized trajectory |
| path_pose_count_typical | 2 direct poses, sometimes 3 with detour midpoint |
| kinodynamic_constraints | NO/PARTIAL: simple z/radius/speed proxy, no dynamics optimizer |
| vehicle_model_constraints | PARTIAL: safety radius and simple ground height/step proxy |
| dynamic_obstacle_avoidance | NO |
| planner_recovery_present | PARTIAL: stale-goal/low-gain/blacklist/timeout logic |
| real_map_validated | NO, only limited shadow with processed global cloud |

Air planner: samples candidate rings/yaw/z levels, scores unknown/frontier/coverage/novelty/clearance/sector terms, rejects occupied/low-clearance/revisit candidates, and checks direct or one-midpoint path using swept line samples against occupied point clearance. It does not implement the upstream FUEL information structure, B-spline trajectory optimization, yaw trajectory, dynamic feasibility, or controller-compatible setpoints.

Ground planner: samples grid or ring candidates, scores semantic frontier/coverage/traversability/clearance/novelty, applies simple step-height/support/clearance proxies, and checks direct or one-midpoint geometric path. It does not implement full TARE graph search/traversability mapping, slope/support surface modeling, footprint swept volume, or local planner integration.

Search algorithms: there is no full A*/Dijkstra/RRT/kinodynamic graph search. Path checking is segment sampling, not volumetric swept body checking. The output is not directly suitable for a real controller without a follower/trajectory adapter.

planning_feasibility=PASS_SYNTHETIC_COLLISION_SAFE
