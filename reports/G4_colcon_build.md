# G4 Colcon Build

Generated: 2026-06-24T15:12:26+08:00


## Command
```bash
cd /home/nuaa/ZHY/Ground_Explore_v1/ros2_ws && source /opt/ros/humble/setup.bash && colcon build --symlink-install
```

### Output
```text
Starting >>> explore_lite_msgs
Starting >>> multirobot_map_merge
Finished <<< explore_lite_msgs [7.51s]
Starting >>> explore_lite
Finished <<< explore_lite [18.2s]

```
exit_code=130
NOTE: Full build interrupted after hanging with multirobot_map_merge unfinished. Falling back to explore_lite target.

## Command
```bash
cd /home/nuaa/ZHY/Ground_Explore_v1/ros2_ws && source /opt/ros/humble/setup.bash && colcon build --symlink-install --packages-up-to explore_lite
```

### Output
```text
Starting >>> explore_lite_msgs
Finished <<< explore_lite_msgs [1.06s]
Starting >>> explore_lite
Finished <<< explore_lite [0.49s]

Summary: 2 packages finished [1.89s]

```
exit_code=0

## Command
```bash
cd /home/nuaa/ZHY/Ground_Explore_v1/ros2_ws && source /opt/ros/humble/setup.bash && source install/setup.bash && ros2 pkg list | grep -E "explore|explore_lite|map_merge"
```

### Output
```text
explore_lite
explore_lite_msgs

```
exit_code=0
