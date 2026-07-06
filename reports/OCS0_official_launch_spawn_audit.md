# OCS0 Official Launch Spawn Audit

Generated: 2026-07-01

official_launch_exists=PASS
spawn_entity_found=PASS
default_spawn_x=-2.00
default_spawn_y=-0.50
default_spawn_z=0.01
default_spawn_yaw=0.00
can_patch_local_copy=YES

The official file is `/opt/ros/humble/share/nav2_bringup/launch/tb3_simulation_launch.py`. It declares `x_pose`, `y_pose`, `z_pose`, and `yaw`, then passes them to `gazebo_ros spawn_entity.py` as `-x`, `-y`, `-z`, and `-Y`. The v4 path keeps this official structure but changes the local copy defaults to a center-safe pose.
