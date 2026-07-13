# Guard Navigate Action Host Probe

`host_runtime/p13k/p13k_guard_navigate_action_probe.sh` starts only the cmd_vel monitor and goal guard after confirming a clean P13C graph. It sends no goal and does not start explore_lite.

PASS requires `/p13c/explore_goal_guard`, one server on `/navigate_to_pose`, zero servers on `/p13c/navigate_to_pose`, a `/compute_path_to_pose` client visible in guard node info, and zero nonzero cmd_vel messages.

The probe was not executed in the Codex DDS sandbox.
