# O3 Costmap Out Of Bounds Diagnosis

Generated: 2026-06-30T10:55:30+08:00

## Execution Status

Full live costmap sampling was not reliable from the Codex sandbox because ROS CLI calls failed with transport/socket permission errors or the sandbox rerun did not preserve the host-success core state.

## Evidence From Successful Host Run Log

```text
Robot is out of bounds of the costmap!
Sensor origin at (-2.06, -0.50) is out of map bounds (0.00, 0.00) to (4.98, 4.98).
```

This means the robot/sensor pose was initially outside the current global costmap or SLAM map bounds. The warning may be transient during map initialization, but it is potentially blocking until a manual goal proves planning and control work.

## Result Fields

costmap_out_of_bounds_warning=YES
transient_costmap_warning=UNKNOWN
robot_map_pose_available=FAIL
robot_in_global_costmap_bounds=UNKNOWN
costmap_frame_mismatch=UNKNOWN
nav2_allow_unknown=UNKNOWN
use_sim_time_consistent=UNKNOWN
costmap_bounds_blocking=UNKNOWN
root_cause=Global costmap reported robot/sensor outside map bounds; live TF/map/costmap samples could not be trusted from the Codex sandbox.

## Next Valid Diagnostic Command

Run this after the host terminal reports `PASS` or `PARTIAL_WITH_COSTMAP_WARNING`:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/test_nav2_manual_goal.sh
```
