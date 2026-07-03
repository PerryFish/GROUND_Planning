# Ground Explore V4 E5 explore_lite Frontier/Goal Validation

Generated: 2026-06-29T16:49:10+08:00

## Result

explore_lite_pkg_visible=PASS
explore_node=FAIL
frontier_topic=NONE
frontier_generated=FAIL
frontier_count_observed=unknown
explore_goal_sent=FAIL
explore_goal_accepted=FAIL
explore_cmd_vel_nonzero_seen=FAIL
explore_odom_moved_distance_m=0
use_sim_time_consistent=FAIL
explore_costmap_topic_match=FAIL
robot_base_frame_match=FAIL
root_cause=explore_lite is now buildable and sourceable, but current core processes are not alive, so frontier and goal flow could not be validated live.

## Fix Applied

Created:

```text
/home/nuaa/ZHY/Ground_Explore_v4/config/explore_lite_ground_v4.yaml
```

Purpose:

- `use_sim_time: true`
- `robot_base_frame: base_footprint`
- `costmap_topic: /map`
- `costmap_updates_topic: /map_updates`
- `visualize: true`
- `transform_tolerance: 1.0`
- `progress_timeout: 60.0`

`scripts/run_m_explore.sh` now uses:

```bash
ros2 run explore_lite explore --ros-args --params-file /home/nuaa/ZHY/Ground_Explore_v4/config/explore_lite_ground_v4.yaml --log-level debug
```

This is required because the upstream `explore.launch.py` only exposes `use_sim_time` and `namespace`, not `params_file`.
