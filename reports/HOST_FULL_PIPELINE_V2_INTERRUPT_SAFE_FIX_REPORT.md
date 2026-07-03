# HOST Full Pipeline V2 Interrupt-Safe Fix Report

Generated: 2026-07-01T10:56:00+08:00

## Why Ctrl+C Previously Lost Summary And Package

The previous `host_run_full_visual_explore_pipeline_v2.sh` generated `HOST_FULL_PIPELINE_V2_FINAL_SUMMARY.md` and `latest_host_full_visual_explore_package_v2.tar.gz` only at the sequential tail of the script. There was no `trap INT`, no `trap TERM`, no `trap EXIT`, and no reusable finalizer. If Ctrl+C happened during official launch waiting, snapshot collection, repair, fallback, manual goal, or explore_lite, Bash exited before reaching analyze/export.

## New Finalizer

Added:

`/home/nuaa/ZHY/Ground_Explore_v4/scripts/finalize_host_full_pipeline_v2.sh`

It can be run at any time against `GROUND_EXPLORE_RUN_DIR` or `test-log/latest`. It creates both:

- `/home/nuaa/ZHY/Ground_Explore_v4/test-log/latest/HOST_FULL_PIPELINE_V2_FINAL_SUMMARY.md`
- `/home/nuaa/ZHY/Ground_Explore_v4/test-log/latest/HOST_FULL_PIPELINE_V2_PARTIAL_SUMMARY.md`

It calls the v2 analyzer when available, falls back to a minimal summary if analysis fails, then calls the v2 exporter. If the exporter fails, it still creates a minimal fixed-path tarball.

## New Recover Script

Added:

`/home/nuaa/ZHY/Ground_Explore_v4/scripts/recover_last_host_full_pipeline_run.sh`

It finds the newest `/home/nuaa/ZHY/Ground_Explore_v4/test-log/*host_full_visual_explore_v2*` directory and runs the finalizer on it. If no v2 run exists, it falls back to `test-log/latest`.

## Pipeline V2 Trap Fix

`host_run_full_visual_explore_pipeline_v2.sh` now defines:

- `FINALIZED=0`
- `INTERRUPTED=0`
- `FINALIZER_REASON=UNKNOWN`
- `finalize()`
- `trap 'INTERRUPTED=1; finalize INTERRUPTED; exit 130' INT`
- `trap 'finalize TERMINATED; exit 143' TERM`
- `trap 'finalize EXIT' EXIT`

Normal completion explicitly calls `finalize NORMAL`. The EXIT trap is idempotent because `FINALIZED=1` prevents duplicate finalization. Each phase also appends to:

`$RUN_DIR/summaries/stage_status.md`

## Recovery Result

This run did not start Gazebo/RViz/Nav2/explore. It only recovered the interrupted run logs and repackaged them.

interrupted_run_recovery_attempted=YES
final_summary_created=PASS
partial_summary_created=PASS
package_created=PASS
package_path=/home/nuaa/ZHY/Ground_Explore_v4/latest_host_full_visual_explore_package_v2.tar.gz

Recovered blocker:

`robot_state_publisher/body fixed TF is missing.`

## User Command

Run only:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/host_run_full_visual_explore_pipeline_v2.sh
```

If Ctrl+C happens again, check:

`/home/nuaa/ZHY/Ground_Explore_v4/test-log/latest/HOST_FULL_PIPELINE_V2_PARTIAL_SUMMARY.md`

The final summary path is still:

`/home/nuaa/ZHY/Ground_Explore_v4/test-log/latest/HOST_FULL_PIPELINE_V2_FINAL_SUMMARY.md`

If the summary is not enough, upload:

`/home/nuaa/ZHY/Ground_Explore_v4/latest_host_full_visual_explore_package_v2.tar.gz`
