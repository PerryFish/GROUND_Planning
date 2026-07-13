# Owned Process Cleanup

`p13_stop_owned.sh` now stops owned processes in explicit priority order: explore_lite, guard, planner client, planner_server, bag play, recorder, projector, TF bridge, cmd_vel monitor. It waits up to 10 seconds after SIGINT before SIGTERM and records `clean_sigint_exit_count`, `sigterm_required_count`, and `stale_pid_count`. No pkill or killall is used.
