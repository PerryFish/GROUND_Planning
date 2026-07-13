# Guard argument parsing root cause

The old entry order was `ArgumentParser.parse_args()` followed by `rclpy.init()` and node construction. Standard argparse therefore saw ROS remap tokens as unknown application options and terminated before rclpy could process them.

The fixed order is: retain original argv, call `remove_ros_args()` for the strict application parser, pass the original argv to `rclpy.init(args=...)`, construct `ExploreGoalSafetyGuard`, spin, destroy the node, and call shutdown only while the context remains valid.

This is not `parse_known_args()`: invalid application options still return nonzero and are covered by a negative unit test.

