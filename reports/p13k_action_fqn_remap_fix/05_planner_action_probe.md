# Planner Action Host Probe

`host_runtime/p13k/p13k_planner_action_probe.sh` prepares a host-only probe. It checks a clean domain, starts the cmd_vel monitor, derived bag playback, planar TF bridge, projector and planner, then configures and activates the planner.

It sends no action goal. PASS requires global compute server count 1, namespaced count 0, server node `/p13c/planner_server`, lifecycle `active`, and zero nonzero cmd_vel messages. All processes are owned through the P13C manifest and cleaned with targeted signals.

The probe was not executed in the Codex DDS sandbox.
