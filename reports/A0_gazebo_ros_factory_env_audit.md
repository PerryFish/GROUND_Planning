# A0 Gazebo ROS Factory Environment Audit

Generated: 2026-06-30

gazebo_ros_pkg=PASS
libgazebo_ros_init_exists=PASS
libgazebo_ros_factory_exists=PASS
gazebo_plugin_path_contains_ros_lib=FAIL
ld_library_path_contains_ros_lib=PASS
world_only_model_exists=PASS
waffle_model_exists=PASS
a_dwa_pollution_present=NO
fastdds_udp_only_enabled=NO

## Evidence

- `ros2 pkg prefix gazebo_ros` resolves to `/opt/ros/humble`.
- `libgazebo_ros_init.so`, `libgazebo_ros_factory.so`, and `libgazebo_ros_state.so` exist under `/opt/ros/humble/lib`.
- `ldd /opt/ros/humble/lib/libgazebo_ros_factory.so` resolves ROS/Gazebo dependencies.
- Before this fix, `GAZEBO_PLUGIN_PATH` was empty.
- `LD_LIBRARY_PATH` already contained `/opt/ros/humble/lib`.
- `world_only.model` and `waffle.model` exist under `/opt/ros/humble/share/nav2_bringup/worlds`.

root_cause_guess=Gazebo ROS factory plugins exist, but the host visual environment did not explicitly export /opt/ros/humble/lib in GAZEBO_PLUGIN_PATH, so gzserver could run without exposing /gazebo and /spawn_entity.
