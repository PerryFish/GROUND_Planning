# Graph Discovery Strategy

Each node discovery attempt uses `ROS2CLI_DISABLE_DAEMON=1 ros2 node list`, preserves the CLI return code, writes stdout/stderr separately and checks the complete FQN. The runner does not stop/start the ROS daemon inside the loop.

A new rclpy graph probe was not required because bounded non-daemon CLI polling is directly mockable and the two prior host probes proved DDS graph discovery succeeds in the same environment.
