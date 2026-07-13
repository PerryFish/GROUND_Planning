# Smoke blocker and minimal fix

First failure time: 2026-07-12 14:55:27 +0800, immediately after `STARTING_TF_BRIDGE`.

First failing component: node `/p13c/ground_tf_bridge`, source topic `/aft_mapped_to_init`, intended output `/ground/odom`, intended transforms `map -> odom -> base_footprint`.

Exact error: `rclpy.exceptions.ParameterAlreadyDeclaredException: ('Parameter(s) already declared', ['use_sim_time'])` at the bridge constructor's explicit `declare_parameter("use_sim_time", True)`. ROS 2 had already declared the built-in parameter from the `-p use_sim_time:=true` override.

The single runtime fix removes that redundant declaration. It does not change odometry flattening, quaternion/yaw math, TF frames, topics, or algorithm parameters.

Before: bridge exited immediately; map false; main rc 2; stale PID count 1. After offline validation: Python compilation passed, two no-DDS bridge unit tests passed, all 14 first-start mock tests passed, and clean-smoke dry-run passed. A new host smoke is required for online post-fix metrics.

