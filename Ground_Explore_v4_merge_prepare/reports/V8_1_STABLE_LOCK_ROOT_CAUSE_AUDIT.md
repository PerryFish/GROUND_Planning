# V8.1 Stable Lock Root Cause Audit

Generated: 2026-07-01

V8 improved over V7: the robot returned to the bounded exploration area and the candidate logs show usable scan, odom, TF, and IMU evidence.

V8 candidate 1 through 6 had stable indicators:

- scan_received=PASS
- scan_valid_count=360
- odom_received=PASS
- odom_close_to_spawn=PASS
- tf_odom_base_ready=PASS
- tf_base_static_ready=PASS
- IMU roll/pitch stable
- inside_bounds=PASS

The primary failure was overly strict handling of ENTITY_STATE_UNAVAILABLE. Gazebo logs also showed libgazebo_ros_state.so had an incorrect plugin type when loaded with gzserver -s, so entity state cannot remain a hard gate for candidate acceptance.

The robot appearing and disappearing is most likely the in-place delete/spawn candidate phase. V8 did not accept and lock the first stable degraded candidate, so the user saw continued respawn behavior.

V8.1 strategy:

clean stale
single Gazebo
spawn candidate
sensor/odom/TF/IMU stable
degraded physics pass if entity unavailable
stable lock selected pose
stop delete/spawn
open RViz observe
start SLAM
check map->odom sanity
start Nav2
manual goal
explore_lite
