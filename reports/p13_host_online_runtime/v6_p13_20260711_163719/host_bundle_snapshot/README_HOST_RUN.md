# P13 Host Online Runtime Bundle

This bundle is meant to run from a normal Ubuntu 22.04 / ROS 2 Humble terminal with DDS socket permissions enabled. It does not start a real vehicle driver, controller_server, BT Navigator execution, velocity smoother, Gazebo, or any nonzero cmd_vel source.

## Commands

```bash
cd /home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping
bash host_runtime/p13/p13_host_preflight.sh
bash host_runtime/p13/p13_run_derived_online.sh
```

If the derived bag online planner and guarded explore pass, run raw end-to-end only after setting the validated FAST-LIVO LIO-only command:

```bash
FAST_LIVO_LAUNCH_CMD='ros2 launch <fast_livo_pkg> <lio_only.launch.py> ...' \
  bash host_runtime/p13/p13_run_raw_end_to_end.sh
```

## Safety

The runtime monitors:

- `/cmd_vel`
- `/cmd_vel_nav`
- `/cmd_vel_smoothed`
- `/cmd_vel_safe`

The provided scripts do not start Nav2 controller_server, BT Navigator execution, recovery behavior execution, or any base driver.

## Outputs

Reports are written to:

```text
/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping/reports/p13_host_online_runtime/
```

After a run, collect or refresh the packaged result with:

```bash
bash host_runtime/p13/p13_collect_results.sh
```

This creates:

- `p13_host_runtime_summary.txt`
- `p13_host_runtime_summary.json`
- `p13_host_runtime_latest.tar.gz`
- `p13_host_runtime_latest.tar.gz.sha256`

