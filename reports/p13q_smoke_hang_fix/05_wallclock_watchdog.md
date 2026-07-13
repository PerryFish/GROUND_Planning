# Wallclock Watchdog

`p13q_wallclock_watchdog.sh` is started independently after manifest initialization. It checks the main PID every five wall seconds. At the 360-second default it captures bounded node/topic/action queries, process and stage snapshots, writes `SMOKE_TOTAL_WALL_TIMEOUT`, then sends SIGINT to the main runner. It allows 20 seconds for normal cleanup before SIGTERM.

It never uses ROS time, never waits on RViz/bag/explore, never uses pkill/killall and does not target unrelated processes. The host command adds an outer 420-second INT/TERM timeout.
