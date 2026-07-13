# Changes Manifest

- Added `host_runtime/p13c/p13c_action_contract.sh`: shared absolute targets, relative source remaps and strict FQN gate.
- Updated `host_runtime/p13c/p13c_run_clean_smoke.sh`: shared planner/explore remaps, precise FQN mismatch classes and contract evidence.
- Updated `host_runtime/p13c/p13c_run_full_derived.sh`: sources the shared contract; not executed.
- Updated `host_runtime/p13c/p13c_run_raw_end_to_end.sh`: sources the shared contract; not executed.
- Updated `host_runtime/p13c/tests/test_p13c_action_parser.sh`: validates shared contract evidence integration.
- Added `host_runtime/p13k/p13k_planner_action_probe.sh`.
- Added `host_runtime/p13k/p13k_guard_navigate_action_probe.sh`.
- Added `host_runtime/p13k/tests/test_p13k_action_remaps.sh`.

Algorithm changes: FAST-LIVO NO; map NO; planar TF NO; Nav2/Navfn NO; explore NO; guard NO.
