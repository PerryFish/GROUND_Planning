# ROS argument preservation

Unit tests pass a mixed argv containing application options and:

```text
--ros-args -r __ns:=/p13c -r __node:=explore_goal_guard -p use_sim_time:=true
```

The application parser receives none of those ROS tokens, while the exact original list is preserved for `rclpy.init(args=...)`. Tests confirm node-name, namespace, and simulated-time overrides are retained. An explicitly invalid application option still raises argparse `SystemExit` with a nonzero code.

