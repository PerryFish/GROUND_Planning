# Latest Host Evidence

Source report: `reports/p13c_clean_full_pipeline/v6_p13c_smoke_20260713_103750_135523484_1095332`.

The manifest anchored planner executable PID 1097812 with start ticks 7466782 and executable `/opt/ros/humble/lib/nav2_planner/planner_server`. Its command used the params file under this report's `config` directory. The process tree also contained manager wrapper 1097803 and `ros2 run` wrapper 1097805 in PGID 1097805.

The old cleanup logged `UNOWNED_SKIP reason=report_dir`, although the serialized report directory equals the cleanup report directory. Independently, planner logs repeatedly reported `Action callback is still running and missed deadline to stop`; manual SIGINT and SIGTERM did not remove the executable, wrappers, planner node or global-costmap nodes.

Classification: the old single-leaf cleanup and ownership handling were insufficient, and the planner additionally required a bounded forced-shutdown fallback.
