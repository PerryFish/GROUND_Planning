# Guard entrypoint fix

`build_parser()` defines only application arguments. `split_cli_args()` uses `rclpy.utilities.remove_ros_args`, strictly parses the remaining application argv, and returns the untouched original argv for rclpy. `main(args=None)` initializes rclpy with that original argv before node construction.

The node continues to use the base name `explore_goal_guard`; it does not hard-code a namespace or redeclare `use_sim_time`. Normal SIGINT does not call shutdown twice.

