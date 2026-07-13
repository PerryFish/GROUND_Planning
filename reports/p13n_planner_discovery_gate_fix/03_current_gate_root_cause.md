# Current Gate Root Cause

The old generic liveness gate slept two seconds, verified PID/start time, then made one `ROS2CLI_DISABLE_DAEMON=1 ros2 node list` call. A missing exact FQN returned 45 immediately.

`p13c_verify_role` then assigned `PROCESS_DIED_EARLY` to every nonzero gate return, including node-not-found and graph-query errors. This contradicted the manifest, cleanup and runtime metrics.

Root cause: `READINESS_GATE_TOO_EARLY` combined with incorrect failure-class flattening.
