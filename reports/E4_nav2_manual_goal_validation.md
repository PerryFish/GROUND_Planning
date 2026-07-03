# Ground Explore V4 E4 Nav2 Manual Goal Validation

Generated: 2026-06-29T16:48:57+08:00

## Result

manual_goal_generation_method=FAIL
manual_goal_accepted=FAIL
nav2_plan_seen=FAIL
manual_cmd_vel_nonzero_seen=FAIL
manual_odom_moved_distance_m=0
nav2_manual_goal_result=FAIL
costmap_out_of_bounds_warning=YES
root_cause=Current Gazebo/Nav2/SLAM core processes are not alive in this run, so the script correctly refused to send an invalid NavigateToPose goal.

## Script Fix

`scripts/test_nav2_manual_goal.sh` now generates the preferred test goal from TF:

- Try `map -> base_footprint`.
- Fall back to `map -> base_link`.
- Parse current x/y/yaw.
- Generate a forward goal 0.8 m ahead using current yaw.
- Fall back to fixed test poses only when TF pose acquisition fails.

## Output

See:

```text
/home/nuaa/ZHY/Ground_Explore_v4/test-log/latest/nav2_manual_goal_test.md
```

Next valid run:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/run_tb3_nav2_slam.sh
cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/test_nav2_manual_goal.sh
```
