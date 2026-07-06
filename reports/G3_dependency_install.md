# G3 Dependency Install

Generated: 2026-06-29T15:21:00+08:00

## Commands Executed

```bash
source /opt/ros/humble/setup.bash
sudo apt update
sudo apt install -y python3-colcon-common-extensions python3-rosdep python3-vcstool python3-pip ros-humble-navigation2 ros-humble-nav2-bringup ros-humble-slam-toolbox ros-humble-turtlebot3 ros-humble-turtlebot3-gazebo ros-humble-turtlebot3-msgs ros-humble-turtlebot3-description ros-humble-xacro ros-humble-tf-transformations ros-humble-rviz2 ros-humble-gazebo-ros ros-humble-gazebo-ros-pkgs ros-humble-nav2-msgs ros-humble-geometry-msgs ros-humble-visualization-msgs
rosdep update || true
cd /home/nuaa/ZHY/Ground_Explore_v4/ros2_ws
rosdep install --from-paths src --ignore-src -r -y || true
rosdep check --from-paths src --ignore-src || true
grep -R "<depend>\|<build_depend>\|<exec_depend>" -n src/m-explore-ros2/*/package.xml || true
ls /opt/ros/humble/share/turtlebot3_gazebo || true
ros2 pkg prefix turtlebot3_gazebo || true
```

## Apt Result

```text
dependency_install=PARTIAL
sudo_usable=NO
sudo_error=The "no new privileges" flag is set, which prevents sudo from running as root.
```

The package cache shows `ros-humble-turtlebot3-gazebo` is available from the configured ROS apt mirror but not installed:

```text
ros-humble-turtlebot3-gazebo:
  Installed: none
  Candidate: 2.3.8-1jammy.20260425.092757
```

## Installed Dependencies Already Present

- `python3-colcon-common-extensions`
- `python3-rosdep`
- `python3-vcstool`
- `python3-pip`
- `ros-humble-navigation2`
- `ros-humble-nav2-bringup`
- `ros-humble-slam-toolbox`
- `ros-humble-turtlebot3`
- `ros-humble-turtlebot3-msgs`
- `ros-humble-turtlebot3-description`
- `ros-humble-xacro`
- `ros-humble-tf-transformations`
- `ros-humble-rviz2`
- `ros-humble-gazebo-ros`
- `ros-humble-gazebo-ros-pkgs`
- `ros-humble-nav2-msgs`
- `ros-humble-geometry-msgs`
- `ros-humble-visualization-msgs`

## Rosdep Result

```text
rosdep_update=FAIL_NETWORK_RESTRICTED
rosdep_install=NO_SOURCE_PACKAGES
rosdep_check=NO_SOURCE_PACKAGES
```

Rosdep could not update remote sources due network restrictions, and no m-explore package.xml files exist in v4 yet because G2 clone failed.

## TurtleBot3 Gazebo Check

```text
/opt/ros/humble/share/turtlebot3_gazebo=missing
ros2 pkg prefix turtlebot3_gazebo=/home/nuaa/ZHY/A_DWA/install/turtlebot3_gazebo
```

The `ros2 pkg prefix` result indicates the interactive environment had an unrelated `A_DWA` overlay visible. The v4 scripts intentionally start from `/opt/ros/humble` and v4 install space to avoid relying on unrelated workspaces.

## Missing Dependency List

- `ros-humble-turtlebot3-gazebo`
- `m-explore-ros2` source checkout

## Manual Fix Command

Run in a normal terminal with working sudo:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4
sudo apt update
sudo apt install -y ros-humble-turtlebot3-gazebo
```

## Decision

Proceed to G4, but full launch cannot pass until `ros-humble-turtlebot3-gazebo` and `m-explore-ros2` source are available.
