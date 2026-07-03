# HOST Full Visual Explore Pipeline Report

Generated: 2026-06-30T22:05:00+08:00

This report is created during script setup. It will be overwritten with run-specific results when:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/host_run_full_visual_explore_pipeline.sh
```

## Why One-Command Pipeline

The host screenshot showed Gazebo/RViz windows, but RViz reported `Frame [map] does not exist` and `No map received`. The full pipeline script now validates the upstream chain automatically instead of asking the user to run many separate commands.

## Three Files To Check After Running

1. `/home/nuaa/ZHY/Ground_Explore_v4/test-log/latest/HOST_FULL_PIPELINE_FINAL_SUMMARY.md`
2. `/home/nuaa/ZHY/Ground_Explore_v4/reports/HOST_FULL_VISUAL_EXPLORE_PIPELINE_REPORT.md`
3. `/home/nuaa/ZHY/Ground_Explore_v4/latest_host_full_visual_explore_package.tar.gz`
