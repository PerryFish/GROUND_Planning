# Derived Online Runtime

Not executed in this Codex environment after DDS probe failure. P13 generated `host_runtime/p13/p13_run_derived_online.sh` for host execution.

The script replays only `/aft_mapped_to_init`, `/cloud_registered`, `/tf`, `/tf_static`, and `/path`; it does not replay recorded `/map`. It starts ground TF bridge, P12 live projector, readiness gate, Nav2 planner_server, online ComputePathToPose client, explore guard, cmd_vel monitor, and a lightweight evidence recorder.

Result in current environment: HOST_EXECUTION_REQUIRED.
