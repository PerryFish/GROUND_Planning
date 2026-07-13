# Nav2 Dynamic Planner

Result: `BLOCKED_BY_INVALID_CANONICAL_MAP`.

Safe planner parameters were created in `validation_config/p11_nav2_safe_planner_params.yaml`:
- `allow_unknown=false`
- `robot_radius=0.30`
- `plugins=["static_layer", "inflation_layer"]`
- `inflation_radius=0.45`

Footprint source: no trusted real chassis dimensions were found, so P11 used `conservative_validation_radius=0.30 m` and marks real footprint validation as blocked.

Offline footprint path check on the canonical map:
- valid candidate goals: 14
- success count: 1
- success rate: 0.07142857142857142
- collision path count: 1
- unknown path count: 0
- out-of-bounds path count: 0

Actual Nav2 run was attempted with dynamic `/map` and `/tf`. It exposed a bag-play QoS incompatibility on `/map` and planner warnings that the robot was out of costmap bounds. This reinforces the canonical map/planner readiness blocker rather than proving safe planning.
