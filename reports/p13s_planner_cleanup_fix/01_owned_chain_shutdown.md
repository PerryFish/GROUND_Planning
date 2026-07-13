# Owned Chain Shutdown

The process manager now records an immutable leaf-to-root chain for every managed role. Each entry includes PID, PPID, PGID, start ticks, complete command line and executable realpath.

Planner shutdown order is:

1. bounded lifecycle shutdown request;
2. identity-verified SIGINT, leaf to root;
3. bounded wait;
4. identity-verified SIGTERM, leaf to root;
5. bounded wait;
6. identity-verified SIGKILL, leaf to root, only if still required;
7. verify no owned process remains and no planner/global-costmap/transform-listener node remains.

The planner leaf also requires a params-file path under the owning report's `config` directory before any signal. A forced SIGKILL cleanup returns 70 and records `CLEAN_FORCED_SIGKILL`, so it cannot be reported as a functional PASS.
