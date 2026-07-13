# Changes Manifest

Added:

- `host_runtime/p13q/p13q_wallclock_watchdog.sh`
- `host_runtime/p13q/p13q_supervisor.sh`
- `host_runtime/p13q/p13q_runtime_monitor.py`
- `host_runtime/p13q/tests/test_p13q_wallclock_supervisor.sh`

Updated runner/runtime files:

- `host_runtime/p13c/p13c_run_clean_smoke.sh`
- `host_runtime/p13c/p13c_runtime_gate.sh`
- `host_runtime/p13c/p13c_common.sh`
- `host_runtime/p13c/p13c_process_manager.sh`
- `host_runtime/p13c/p13c_select_isolated_domain.sh`
- `host_runtime/p13c/p13c_preflight.sh`
- `host_runtime/p13i/tools/p13i_runtime_observability.py`

Updated explore integration only: `explore.cpp` gained an action-name parameter and bounded connection wait; package rebuilt. Frontier, map, Navfn and guard algorithms were not modified.
