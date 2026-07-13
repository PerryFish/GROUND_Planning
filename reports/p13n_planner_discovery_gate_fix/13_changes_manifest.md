# Changes Manifest

Updated:

- `host_runtime/p13c/p13c_runtime_gate.sh`: shared layered planner gate, classification, timeline, snapshots and optional hold.
- `host_runtime/p13c/p13c_run_clean_smoke.sh`: shared gate integration and precise failure evidence.
- `host_runtime/p13k/p13k_planner_action_probe.sh`: shared gate integration.
- `host_runtime/p13l/p13l_guard_compute_contract_probe.sh`: shared gate integration.
- `host_runtime/p13c/p13c_run_full_derived.sh`: explicit shared gate source; not executed.
- `host_runtime/p13c/p13c_run_raw_end_to_end.sh`: explicit shared gate source; remains deferred and was not executed.
- `host_runtime/p13l/tests/test_p13l_action_contract.sh`: recognizes the layered shared gate.

Added `host_runtime/p13n/tests/test_p13n_planner_readiness.sh`.

P13L action contract and all algorithms remain unchanged.
