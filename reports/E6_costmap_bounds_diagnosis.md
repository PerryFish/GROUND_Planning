# Ground Explore V4 E6 Costmap Bounds Diagnosis

Generated: 2026-06-29T16:49:20+08:00

## Result

costmap_out_of_bounds_warning=YES
nav2_param_patch=NO
nav2_allow_unknown=NOT_CHECKED
root_cause=Latest TB3/Nav2 log still contains a global costmap bounds warning; live TF/map/costmap sampling could not be completed because the current launch PID is not alive.

## Evidence

`test-log/latest/tb3_nav2_slam.log` contains:

```text
Robot is out of bounds of the costmap!
Sensor origin at (-2.06, -0.50) is out of map bounds (0.00, 0.00) to (4.98, 4.98).
```

## Interpretation

The warning may be transient during startup while SLAM map/global costmap are initializing, but it can block Nav2 planning if persistent. The next valid run should sample:

```bash
timeout 5 ros2 run tf2_ros tf2_echo map base_footprint
timeout 5 ros2 topic echo /map_metadata --once
timeout 5 ros2 topic echo /global_costmap/costmap --once
timeout 5 ros2 param get /planner_server GridBased.allow_unknown
```

No Nav2 parameter override was created in this round because manual goal was not executed against a live core process.
