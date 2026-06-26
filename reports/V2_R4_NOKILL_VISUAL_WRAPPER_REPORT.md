# V2 R4 No-Kill Visual Wrapper Report

## Created Files

- `run_v2_restore_visual_nokill.sh`
- `stop_v2_restore_visual_owned.sh`
- `list_v2_restore_visual_owned.sh`

## Behavior

- Does not call `scripts/run_smoke_test_180s.sh`.
- Does not use global `pkill`.
- Does not clean `/dev/shm`.
- Records wrapper-owned process PIDs to `runtime/restore_visual/owned_processes.tsv`.
- Stop script only sends signals to PIDs listed in that owned process file.
- Uses `GROUND_EXPLORE_ROS_DOMAIN_ID`, default `318`.
- Uses `GROUND_EXPLORE_GAZEBO_MASTER_URI`, default `http://127.0.0.1:11510`.
- If `ROS_DOMAIN_ID > 232` and `/opt/ros/humble/share/rmw_cyclonedds_cpp` exists, the wrapper automatically switches to `RMW_IMPLEMENTATION=rmw_cyclonedds_cpp`.
- In the current environment `ros-humble-rmw-cyclonedds-cpp` is not installed, so `ROS_DOMAIN_ID=318` remains incompatible with FastDDS.
- Sources `/opt/ros/humble/setup.bash` through the restored repo environment script.
- Sources V2 `ros2_ws/install/setup.bash` through the restored repo environment script.

## Launch Logic

The wrapper keeps the restored version's core launch sequence:

1. `ros2 launch nav2_bringup tb3_simulation_launch.py slam:=True use_rviz:=False headless:=True`
2. Wait for `/map`, `/tf`, `/scan`, `/odom`, and `/navigate_to_pose`.
3. `ros2 launch explore_lite explore.launch.py`
4. `rviz2 -d /opt/ros/humble/share/nav2_bringup/rviz/nav2_default_view.rviz` when available.

## Manual Observation Command

```bash
cd /home/nuaa/ZHY/Ground_Explore_v2
GROUND_EXPLORE_ROS_DOMAIN_ID=318 \
GROUND_EXPLORE_GAZEBO_MASTER_URI=http://127.0.0.1:11510 \
bash run_v2_restore_visual_nokill.sh
```

## Stop Command

```bash
cd /home/nuaa/ZHY/Ground_Explore_v2
bash stop_v2_restore_visual_owned.sh
```
