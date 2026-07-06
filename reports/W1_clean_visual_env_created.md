# W1 Clean Visual Environment Created

Generated: 2026-06-30

clean_env_script=PASS
fastdds_udp_xml_created=PASS
cyclone_available=FAIL
selected_rmw=rmw_fastrtps_cpp_udp_only
a_dwa_removed_from_env=PASS
clean_gazebo_model_path=PASS

## Files

- `scripts/env_ground_explore_clean_visual.sh`
- `config/fastdds_udp_only.xml`

## Behavior

The clean visual environment script unsets inherited workspace and Gazebo path variables before sourcing `/opt/ros/humble/setup.bash` and the Ground_Explore_v4 workspace `local_setup.bash`. It avoids `ros2_ws/install/setup.bash` because that file contains an A_DWA underlay reference. After sourcing, it filters `/home/nuaa/ZHY/A_DWA` entries from `AMENT_PREFIX_PATH`, `CMAKE_PREFIX_PATH`, `COLCON_PREFIX_PATH`, and Gazebo path variables. It sets `TURTLEBOT3_MODEL=waffle`, `ROS_DOMAIN_ID=58`, `ROS_LOCALHOST_ONLY=1`, and defaults to FastDDS with a UDP-only participant profile to avoid shared-memory transport lock failures.

CycloneDDS was not detected in this environment by `ros2 pkg prefix rmw_cyclonedds_cpp`, so the default visual runtime remains FastDDS UDP-only unless the package is installed later.
