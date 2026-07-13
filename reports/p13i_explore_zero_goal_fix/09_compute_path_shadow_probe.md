# ComputePathToPose shadow probe

`host_runtime/p13i/p13i_compute_path_probe.py` selects a conservative goal only from robot-connected free `/map` cells and calls only `/compute_path_to_pose`. It publishes no cmd_vel and never calls `/navigate_to_pose`.

Its result explicitly contains `MANUAL_COMPUTE_PROBE_NOT_COUNTED_AS_EXPLORE_SUCCESS`. It runs only in P13I diagnostic host mode and was not executed in the Codex DDS sandbox.

Planner logs also proved that the namespaced static layer subscribed to `/p13c/map` and received no map. The launcher now remaps that observed topic to canonical `/map`; Nav2 parameters and Navfn are unchanged.
