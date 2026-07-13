# Tests

Local process simulations passed:

- stuck planner escalates to SIGTERM;
- SIGINT/SIGTERM-resistant planner escalates to SIGKILL and returns 70;
- PID identity is revalidated before signaling;
- stop order is leaf to root;
- three-level wrapper chain is captured and removed;
- planner ROS-node removal evidence is generated;
- no `pkill` or `killall` is used;
- stale planner startup precheck rejects the run.

Existing P13C first-start 14/14, runtime-gate 5/5, P13Q supervisor 18/18, P13C dry-run and Bash syntax checks also pass. No online Nav2 process was started for this verification.
