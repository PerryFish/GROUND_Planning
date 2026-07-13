# Guard Implementation

`host_runtime/p13/tools/p13_explore_goal_guard.py` was upgraded to a real safety guard. It provides `nav2_msgs/action/NavigateToPose` on `/navigate_to_pose`, subscribes to `/map`, uses `map -> base_link`, checks 0.30 m configuration space, relocates within 2.0 m when needed, calls `/compute_path_to_pose`, checks returned paths, publishes `/p13/explore/*` evidence topics, holds valid goals for at least 5 seconds, and writes required CSV/JSON evidence files.

FAST-LIVO, P12 ray-tracing map, dynamic TF, and Nav2 planner parameters were not modified.
