# Pipefail risk audit

Scope: all shell scripts directly under `host_runtime/p13c`, plus the common helper and process manager.

- Removed the unsafe clean-smoke and preflight node-list/grep/wc pipelines.
- Node-list and action-info CLI failures are captured conditionally and preserved.
- Empty graph, unavailable action, zero `pgrep` children, missing manifest, stale PID, and zero log-count matches have explicit normal-state handling.
- Remaining grep pipelines occur as `if` conditions, where a zero match is intentionally tested and does not trigger `set -e`.
- Optional daemon reset, workspace overlays, lifecycle transitions, and signal delivery retain localized tolerance; these do not decide whether the initial ROS graph is clean.
- Bag, runtime file, package, executable, manifest format, ownership capture, and immediate process-exit failures remain fatal.

Unsafe zero-match risks found: 2 direct duplicate probes (clean smoke and preflight). Unsafe zero-match risks fixed: 2. Remaining known unsafe zero-match risks: 0.

