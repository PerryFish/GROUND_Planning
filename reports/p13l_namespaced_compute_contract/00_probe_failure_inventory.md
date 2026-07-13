# P13L Probe Failure Inventory

Latest planner probe: `reports/p13k_planner_action_probes/p13k_planner_action_probe_20260712_172150_548089919_527239`.

- probe exit code: 49
- cleanup exit code: 0
- planner command included `-r compute_path_to_pose:=/compute_path_to_pose`
- `/compute_path_to_pose`: 0 clients, 0 servers
- `/p13c/compute_path_to_pose`: 0 clients, 1 server, `/p13c/planner_server`
- previous result: `PLANNER_ACTION_REMAP_FAILED`

Latest guard probe: `reports/p13k_guard_action_probes/p13k_guard_action_probe_20260712_172321_865606404_531547`. It passed with `/navigate_to_pose` server count 1, clean process shutdown and zero nonzero cmd_vel messages.

```text
old_global_compute_contract_references=7_LEGACY_P13_REFERENCES_IN_4_FILES
valid_namespaced_compute_contract_references=P13C_SHARED_CONTRACT;CLEAN_RUNNER;GUARD_DEFAULT;P13I_PROBE;P13K_PROBES;P13L_PROBE_AND_TESTS
files_requiring_update=host_runtime/p13c/p13c_action_contract.sh;host_runtime/p13c/p13c_run_clean_smoke.sh;host_runtime/p13c/tools/p13c_summarize.py;host_runtime/p13/tools/p13_explore_goal_guard.py;host_runtime/p13i/p13i_compute_path_probe.py;host_runtime/p13i/tools/p13i_runtime_observability.py;host_runtime/p13k/p13k_planner_action_probe.sh;host_runtime/p13k/p13k_guard_navigate_action_probe.sh
```
