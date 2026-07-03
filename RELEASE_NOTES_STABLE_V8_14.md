# Release Notes: Stable V8.14

V8.14 is the stable milestone for the current Ground_Explore_v4 Gazebo + RViz + Nav2 + explore_lite simulation workflow.

Resolved issues:
- Gazebo false fail during service discovery.
- ROS_DOMAIN_ID graph pollution from stale ROS nodes.
- RViz instability and full-config segfault risk.
- Missing FollowPath DWB critics in Nav2 parameters.
- Nav2 lifecycle ownership conflicts.
- Exploration with paths but slow or missing execution.
- Missing return-home attempt after exploration.
- Non-interactive RViz view.

Stable chain:
- Graph quarantine
- Robust Gazebo service gate
- Stable lock
- Interactive lightweight RViz
- SLAM
- Nav2
- Manual goal
- Exploration watchdog
- Return home

Known limits:
- Simulation only.
- No real robot or real base controller is connected.
- RViz can still depend on GPU, display server, or remote desktop quality.
- Exploration quality can vary by map and world configuration.
- GitHub push depends on network access and authentication.
