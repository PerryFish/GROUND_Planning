# Jetson Nano Software Requirements

## Confirmed

- Jetson Nano has ROS2 Humble installed.

This lowers the native Humble installation risk. It does not remove the need to verify the Jetson operating system, L4T/JetPack environment, drivers, performance, DDS network, and real robot interfaces.

## Still Need To Confirm

| item | command or method | required outcome |
| --- | --- | --- |
| Ubuntu version | `lsb_release -a` | Compatible with installed ROS2 Humble environment. |
| L4T / JetPack | `cat /etc/nv_tegra_release` | Known baseline for camera/GPU/driver support. |
| Kernel | `uname -a` | Stable for USB/serial/camera devices. |
| Python version | `python3 --version` | Compatible with ROS2 Humble Python packages. |
| colcon | `which colcon` | Workspace can build local packages. |
| rosdep | `which rosdep` | Dependencies can be resolved. |
| RMW | `echo $RMW_IMPLEMENTATION` | Same or compatible across Jetson and host. |
| ROS_DOMAIN_ID | `echo $ROS_DOMAIN_ID` | Same across Jetson and host. |
| ROS_LOCALHOST_ONLY | `echo $ROS_LOCALHOST_ONLY` | Must be `0` or unset for multi-machine DDS. |
| USB/serial access | `lsusb`, `/dev/tty*`, groups | LiDAR/base/camera accessible by user. |
| Workspace build | `colcon build` dry run plan | Build succeeds without modifying `/opt/ros/humble`. |

## Software To Install Or Confirm

| category | package/tool | why needed |
| --- | --- | --- |
| Source | `git` | Clone release branch. |
| Build | `colcon`, `rosdep`, `python3-pip` | Build and dependency workflow. |
| ROS base | ROS2 Humble base/desktop subset | Runtime and CLI tools. |
| SLAM | `slam_toolbox` | 2D mapping. |
| Navigation | Nav2 packages | Planning, control, costmaps, behavior trees. |
| Fusion | `robot_localization` | Fuse wheel odom and IMU if available. |
| TF | `tf2_tools`, `robot_state_publisher`, `xacro` | Frame validation and URDF publishing. |
| Vision | `image_transport`, `cv_bridge`, `camera_info_manager` | Stereo camera integration. |
| LiDAR | Vendor ROS2 Humble driver | Publish `/scan`. |
| Stereo | Vendor ROS2 Humble driver | Publish image/depth/camera_info topics. |
| Base | Base driver | Publish `/odom`, consume safe velocity command. |
| Diagnostics | `htop`, `tmux`, `chrony`, `tegrastats`, `v4l-utils` | Performance, session, time sync, camera checks. |

## Performance Notes

- Do not plan to run RViz on Jetson Nano for long validation sessions.
- Stereo depth plus SLAM plus Nav2 plus explore_lite on the same Nano can exceed CPU/RAM limits.
- First stage should use remote RViz on the Ubuntu 22.04 host PC.
- If performance is insufficient, run only sensor and base drivers on Jetson; run SLAM/Nav2/explore/RViz on the host.
- Measure CPU, RAM, swap, temperature, dropped frames, `/scan` rate, `/odom` rate, and DDS latency before allowing real motion.

