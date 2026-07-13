# Current Stage Observability

`current_stage.env` is atomically updated with current stage, entry/elapsed wall time, main PID, bag/planner/guard/explore PIDs and last heartbeat wall time. The watchdog copies it on timeout.

This makes a stalled location observable without relying on the last console line or a separate manual watch process.
