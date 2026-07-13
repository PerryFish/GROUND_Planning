# Process manager clean-state semantics

The stop operation now returns zero for a missing, empty, or header-only manifest and emits an explicit clean-state result plus `CLEANUP_NO_OWNED_PROCESS`. A naturally exited PID is recorded as stale without failing cleanup.

Non-header and malformed-row manifests return code 4. Live processes are stopped only after report directory, process start time, command line, executable, and optional ROS domain checks pass. Unowned and mismatched rows are logged and skipped. No `pkill` or `killall` is used.

Validation covered missing-manifest and header-only cases directly.

