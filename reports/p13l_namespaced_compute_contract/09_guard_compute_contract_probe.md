# Guard Compute Contract Probe

Added `host_runtime/p13l/p13l_guard_compute_contract_probe.sh`. It starts only the cmd_vel monitor, planar TF bridge, projector, bag playback, planner and guard. It sends no NavigateToPose or ComputePathToPose goal and does not start explore_lite.

It requires one canonical planner server, at least one discovered guard compute client, one global navigate server and zero nonzero cmd_vel messages. Cleanup is restricted to manifest-owned processes. It was not executed in Codex DDS.
