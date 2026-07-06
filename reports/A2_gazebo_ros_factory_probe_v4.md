# A2 Gazebo ROS Factory Probe v4

Generated: 2026-06-30T16:44:29+08:00

# Gazebo ROS Factory Probe v4 Summary

Generated: 2026-06-30T16:44:29+08:00
run_id=20260630_164339_gazebo_factory_probe_v4

gzserver_alive=FAIL
gazebo_node=FAIL
spawn_entity_service=FAIL
delete_entity_service=FAIL
clock_topic=FAIL
gzclient_alive=NOT_STARTED
gzserver_exit_255=NO
getifaddrs_error=YES
fastdds_shm_error=NO
gazebo_factory_probe_v4=FAIL
root_cause=Gazebo ROS factory did not expose /gazebo, /spawn_entity, /delete_entity, and /clock.

gzserver_log=/home/nuaa/ZHY/Ground_Explore_v4/test-log/latest/gazebo_factory_probe_gzserver.log
gzclient_log=/home/nuaa/ZHY/Ground_Explore_v4/test-log/latest/gazebo_factory_probe_gzclient.log
env_log=/home/nuaa/ZHY/Ground_Explore_v4/test-log/latest/env_gazebo_factory_probe_v4.log

Interpretation:
- Stage A hard pass is gzserver plus /gazebo, /spawn_entity, /delete_entity, and /clock.
- gzclient is treated as optional. A failing GUI client does not block spawn if the factory services exist.
