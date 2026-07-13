# Optional Failure Hold

`P13N_FAILURE_HOLD_SEC` defaults to zero. When explicitly positive, a planner readiness failure captures graph and process snapshots, prints a one-second countdown, then allows the existing precise cleanup to proceed.

It does not bypass cleanup or keep processes indefinitely. The host command sets 15 seconds for one diagnostic rerun.
