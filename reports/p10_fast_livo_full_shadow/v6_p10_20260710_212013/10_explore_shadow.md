# Explore Shadow

Result: `PASS_WITH_WARNINGS`.

Recovered and built old V4 ROS2 `m-explore-ros2` packages in an isolated P10 workspace:
- package: `explore_lite`
- executable: `explore`
- no algorithm source changes.

Runtime isolation:
- explore_lite published frontier markers and sent `navigate_to_pose` action goals.
- A validation-only shadow action server captured goals and returned aborted results to force goal churn without connecting to controller execution.
- No controller server, BT navigator, velocity smoother, or real vehicle interface was started.

Metrics:
- frontier_cycle_count: 20
- distinct_goal_count: 20
- valid_goal_count: 13
- plannable_goal_count: 13
- goal_churn_count: 19
- goal_in_occupied_count: 3
- goal_out_of_bounds_count: 0
- nonzero_cmd_vel_count: 0

Warnings:
- 3 explore_lite centroids fell in occupied cells in the P10 projection map, and several fell outside the robot-connected free component. This is a real shadow finding, not a planner/controller failure.
- The shadow server intentionally aborted goals; therefore real navigation execution and exploration progress are not proven.
