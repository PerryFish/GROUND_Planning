# Explore Observation Heartbeat

After action-contract validation, the runner prints `BEGIN_EXPLORE_OBSERVATION` and a heartbeat every five wall seconds. A wall-time monitor records `/clock`, cloud, odom, map, TF, frontier markers, raw goals, forwarded goals and paths.

Heartbeat contains cumulative functional counts, per-interval topic deltas, process states, bag state, latest clock and wall-time clock stall. One iteration performs only local file/PID reads and cannot block on ROS CLI.

Raw goal, forwarded goal and safe path evidence may end observation early; final PASS remains controlled by the authoritative post-cleanup summarizer.
