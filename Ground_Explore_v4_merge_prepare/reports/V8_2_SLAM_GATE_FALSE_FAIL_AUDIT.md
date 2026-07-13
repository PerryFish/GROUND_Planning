# V8.2 SLAM Gate False Fail Audit

Generated: 2026-07-01

V8.1 already fixed the main V7 physics problems. The robot selected pose was 0.6,0.6,0.08,0.0, with scan_valid_count=360, odom_close_to_spawn=PASS, IMU stable, odom->base TF ready, base static TF ready, stable_lock=PASS, RViz started, and SLAM started.

V8.1 did not start Nav2 because slam_map_odom_ready=FAIL and failure_class=SLAM_MAP_ODOM_UNSTABLE.

That was a false failure. The v8.1 package contains tf_map_odom_v8_1.log with normal transform data:

Translation: [0.000, -0.000, -0.010]
RPY degree: [-0.001, -0.089, 0.000]

This means map->odom existed and was sane. The likely root cause is the shell gate using the exit code of `timeout ros2 run tf2_ros tf2_echo map odom`. tf2_echo is a continuous command, so timeout kills it and returns 124 even after valid Translation/RPY data was written.

V8.2 removes tf2_echo exit-code gating for SLAM sanity. It uses Python rclpy + tf2_ros Buffer lookup_transform with repeated samples. A sane transform like the above must pass.

V8.2 success sequence:

clean stale
single Gazebo
stable lock candidate
open RViz
start SLAM
robust map->odom sanity PASS
start Nav2
short manual goal
explore_lite
summary/package
