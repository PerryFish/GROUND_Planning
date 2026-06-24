# G3 Dependency Install

Generated: 2026-06-24T15:12:01+08:00


## Command
```bash
source /opt/ros/humble/setup.bash && sudo -n apt update
```

### Output
```text
sudo: /etc/sudo.conf is owned by uid 65534, should be 0
sudo: The "no new privileges" flag is set, which prevents sudo from running as root.
sudo: If sudo is running in a container, you may need to adjust the container configuration to disable the flag.

```
exit_code=1

## Command
```bash
source /opt/ros/humble/setup.bash && sudo -n apt install -y python3-colcon-common-extensions python3-rosdep python3-vcstool ros-humble-navigation2 ros-humble-nav2-bringup ros-humble-slam-toolbox ros-humble-turtlebot3 ros-humble-turtlebot3-gazebo ros-humble-turtlebot3-msgs ros-humble-turtlebot3-description ros-humble-xacro ros-humble-tf-transformations ros-humble-rviz2
```

### Output
```text
sudo: /etc/sudo.conf is owned by uid 65534, should be 0
sudo: The "no new privileges" flag is set, which prevents sudo from running as root.
sudo: If sudo is running in a container, you may need to adjust the container configuration to disable the flag.

```
exit_code=1

## Command
```bash
sudo -n rosdep init || true
```

### Output
```text
sudo: /etc/sudo.conf is owned by uid 65534, should be 0
sudo: The "no new privileges" flag is set, which prevents sudo from running as root.
sudo: If sudo is running in a container, you may need to adjust the container configuration to disable the flag.

```
exit_code=0

## Command
```bash
rosdep update || true
```

### Output
```text
Failed to write cache file: [Errno 30] Read-only file system: '/home/nuaa/.ros/rosdep/sources.cache/a4b3c8956ab7a3e6d293ba33b57fac42799e69e6.pickle.tmp.rzop5i9k'
Try running 'sudo rosdep fix-permissions'
reading in sources list data from /etc/ros/rosdep/sources.list.d

```
exit_code=0

## Command
```bash
cd /home/nuaa/ZHY/Ground_Explore_v1/ros2_ws && source /opt/ros/humble/setup.bash && rosdep install --from-paths src --ignore-src -r -y
```

### Output
```text
#All required rosdeps installed successfully

```
exit_code=0
