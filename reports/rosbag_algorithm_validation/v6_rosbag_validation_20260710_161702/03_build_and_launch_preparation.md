# V6-P3-BUILD-AND-LAUNCH-PREP

status: PASS

## Build

- workspace: `/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping/merge_mapping_ws`
- command: `colcon --log-base "$REPORT_DIR/colcon_log" build --build-base "$REPORT_DIR/colcon_build" --install-base "$REPORT_DIR/colcon_install" --symlink-install --event-handlers console_direct+`
- result: colcon_status=0
- packages finished: 8

## Runtime Environment

```bash
source /opt/ros/humble/setup.bash
source "/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping/reports/rosbag_algorithm_validation/v6_rosbag_validation_20260710_161702/colcon_install/setup.bash"
export ROS_DOMAIN_ID=186
export RMW_IMPLEMENTATION=rmw_fastrtps_cpp
export ROS_LOCALHOST_ONLY=1
export ROS_LOG_DIR="/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping/reports/rosbag_algorithm_validation/v6_rosbag_validation_20260710_161702/logs/ros_logs"
```

## Validation Entrypoints

Existing V6 launch files include readonly and planner-only guards that reject `publish_cmd_vel:=true`. This run used `ground_mapping_bridge_readonly.launch.py` and did not start controller, BT navigator, velocity smoother, collision monitor output chain, real base driver, or explore execution.

## Evidence

- `03_colcon_build.log`
- `03_package_build_status.csv`
- `evidence/03_pkg_executables.txt`
- `reproduction_scripts/run_readonly_replay_probe.sh`
