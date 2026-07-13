# Layered Readiness Gate

`p13c_planner_readiness_gate` implements four bounded layers:

1. Process identity: wrapper/child PID, start ticks, command line, executable, zombie state and fatal log patterns.
2. Node discovery: non-daemon graph polling for `/p13c/planner_server` while rechecking process identity.
3. Lifecycle: state queries and state-appropriate configure/activate transitions until active.
4. Compute action: existing strict P13L contract gate.

Defaults are node timeout 30 s, node/lifecycle poll 1 s, lifecycle timeout 45 s, and action timeout 45 s. No readiness stage is skipped.
