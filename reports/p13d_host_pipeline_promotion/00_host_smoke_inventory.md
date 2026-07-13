# Host smoke inventory

P13C2 recovery completion state was updated at 2026-07-12 14:46:59 +0800. The latest candidate report, `v6_p13c_smoke_20260712_145517`, was created at 14:55:17 and `/tmp/p13c_clean_smoke_console.log` was updated at 14:59:32, so it is newer than the control-flow repair.

This is an `ONLINE_HOST_SMOKE`, not a dry-run or old P13B run. Its manifest and logs prove that cmd_vel monitor, planar TF bridge, raytrace projector, rosbag recorder, and FAST-LIVO-derived rosbag playback were launched. It stopped before planner, guard, and explore startup because the readiness gate failed.

Latest online report: `/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping/reports/p13c_clean_full_pipeline/v6_p13c_smoke_20260712_145517`.

