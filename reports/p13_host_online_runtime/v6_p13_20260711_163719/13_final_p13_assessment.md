# Final P13 Assessment

DDS socket probe result: CODEX_RESTRICTED_SANDBOX
Execution environment: CODEX_RESTRICTED_SANDBOX
Host execution required: YES

P13 generated a complete host runtime bundle at:

`/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping/host_runtime/p13`

Static checks passed for all generated shell and Python scripts. Preflight checks passed for ROS 2 Humble, bag readability, workspace setup files, P12 projector, Nav2 planner, Nav2 lifecycle command, explore_lite discovery, and disk space. DDS socket permission failed in the Codex sandbox, so online ROS graph execution was not attempted further.

Overall result: HOST_EXECUTION_REQUIRED_DDS_SANDBOX.

Recommended host commands:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping
bash host_runtime/p13/p13_host_preflight.sh
bash host_runtime/p13/p13_run_derived_online.sh
```

After derived online pass:

```bash
bash host_runtime/p13/p13_run_raw_end_to_end.sh
```
