# P13 Explore Failure Analysis

Previous derived online status must be interpreted as:

- derived_mapping_online=PASS
- derived_dynamic_tf_online=PASS
- derived_nav2_action_online=PASS (10/10)
- derived_explore_online=NOT_PROVEN
- raw_end_to_end=NOT_RUN

Answers:

1. Goal safety guard process started: YES. PID manifest shows `explore_guard` PID 218469.
2. Executable: `python3 host_runtime/p13/tools/p13_explore_goal_guard.py`.
3. Guard action name: `/navigate_to_pose`.
4. explore_lite requested action name from source: relative `navigate_to_pose`, resolving to `/navigate_to_pose` without namespace.
5. Action type: `nav2_msgs/action/NavigateToPose` on both sides.
6. Guard did not call `/compute_path_to_pose` in previous run because it received no raw goal.
7. explore_lite did not reach frontier search; log stopped at `Waiting for costmap to become available, topic: costmap`.
8. explore_lite sent no action goal.
9. forwarded_goal_count=0 was caused by no raw goal received, not by guard rejecting all goals.
10. Namespace/remap error: YES, costmap topic contract error. explore_lite default `costmap_topic` is `costmap`, while P13 live map is `/map`. Previous command did not pass `-p costmap_topic:=/map`.

Failure class: EXPLORE_CONFIGURATION_ERROR_COSTMAP_TOPIC.
