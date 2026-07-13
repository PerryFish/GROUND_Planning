# H1 Host Visual v2 Environment

Generated: 2026-06-30

host_visual_v2_env=PASS
env_preserves_real_HOME=PASS
env_preserves_DISPLAY=PASS
env_preserves_XAUTHORITY=PASS
env_preserves_XDG_RUNTIME_DIR=PASS
a_dwa_removed_from_env=PASS
fastdds_udp_only_default_disabled=PASS

Created:

- `scripts/env_ground_explore_host_visual_v2.sh`

This host GUI environment script preserves real GUI state (`HOME`, `DISPLAY`, `XAUTHORITY`, `XDG_RUNTIME_DIR`), removes A_DWA path pollution from ROS/Gazebo variables, sets `TURTLEBOT3_MODEL=waffle` and `ROS_DOMAIN_ID=58`, and defaults to `rmw_fastrtps_cpp` without `FASTRTPS_DEFAULT_PROFILES_FILE`.

FastDDS UDP-only is now opt-in only:

```bash
GROUND_EXPLORE_USE_FASTDDS_UDP_ONLY=1 source scripts/env_ground_explore_host_visual_v2.sh
```

CycloneDDS is also opt-in only:

```bash
GROUND_EXPLORE_USE_CYCLONE=1 source scripts/env_ground_explore_host_visual_v2.sh
```
