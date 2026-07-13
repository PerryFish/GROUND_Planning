# Jetson Nano Step-By-Step Deployment Guide

This guide is intentionally staged. Do not skip motion-safety stages.

## P0: Confirm Jetson System And ROS2 Humble Environment

Goal: collect system facts only.

Preconditions: Jetson powered safely, no motors enabled.

Commands:

```bash
uname -a
lsb_release -a
cat /etc/nv_tegra_release
df -h
free -h
tegrastats
lsusb
ip addr
ros2 --version
echo $ROS_DISTRO
echo $ROS_DOMAIN_ID
echo $RMW_IMPLEMENTATION
echo $ROS_LOCALHOST_ONLY
```

Acceptance: ROS2 Humble is visible, storage and RAM are not exhausted, devices appear, network address is known.

Failure logs: save command output, `dmesg`, device list, environment variables.

Movement allowed: NO.

## P1: Network And SSH

Goal: make Jetson and host communicate reliably.

Preconditions: P0 complete.

Commands/checks:

```bash
hostname
ip addr
ping <host_ip>
ssh <jetson_user>@<jetson_ip>
echo $ROS_DOMAIN_ID
echo $RMW_IMPLEMENTATION
echo $ROS_LOCALHOST_ONLY
chronyc tracking
```

Configure fixed IP, hostname, SSH, matching `ROS_DOMAIN_ID`, compatible RMW, `ROS_LOCALHOST_ONLY=0` or unset for multi-machine, and chrony time sync.

Acceptance: bidirectional ping, SSH, time sync, and ROS environment agreement.

Failure logs: IP config, route table, firewall status, DDS environment.

Movement allowed: NO.

## P2: Install Or Confirm Base Dependencies

Goal: verify tools needed to build and run.

Preconditions: network and package sources working.

Guide commands:

```bash
which git
which colcon
which rosdep
which python3
which tmux
which htop
which tegrastats
```

Install only after review: `git`, `python3-pip`, `python3-colcon-common-extensions`, `python3-rosdep`, `tmux`, `htop`, `chrony`, `v4l-utils`, LiDAR driver, stereo driver, base driver, `slam_toolbox`, Nav2, `robot_localization`, `tf2_tools`, `robot_state_publisher`, `xacro`, `image_transport`, `cv_bridge`, `camera_info_manager`.

Acceptance: required tools found; do not modify `/opt/ros/humble` manually.

Failure logs: apt errors, rosdep errors, build logs.

Movement allowed: NO.

## P3: Clone Stable Code

Goal: get the V8.18 stable branch.

Command:

```bash
git clone -b stable/v8.18-ctrlc-rviz-shutdown-safe https://github.com/PerryFish/GROUND_Planning.git
```

Acceptance: repository present and readable.

Failure logs: git error, network status, branch availability.

Movement allowed: NO.

## P4: Sensor Driver Bringup

Goal: start real sensor/base publishers without enabling autonomous control.

Checks:

```bash
ros2 topic list
ros2 topic hz /scan
ros2 topic echo /scan --once
ros2 topic hz /odom
ros2 topic echo /odom --once
ros2 topic list | grep stereo
ros2 run tf2_tools view_frames
```

Acceptance: `/scan`, `/odom`, image topics, and TF frames appear with expected rates and frame IDs.

Failure logs: driver console logs, `dmesg`, topic info, TF graph.

Movement allowed: NO, unless base driver must be powered for odom while wheels are raised and motors disabled.

## P5: Read-Only Checks

Goal: capture system and ROS graph state safely.

Commands:

```bash
scripts/real_robot/p2_sensor_only_runtime_audit.sh
scripts/jetson_nano_deployment/jetson_nano_preflight_readonly_check.sh
scripts/jetson_nano_deployment/jetson_nano_ros_graph_readonly_check.sh
```

Acceptance: reports are generated; no `/cmd_vel` is published.

Failure logs: generated read-only reports.

Movement allowed: NO.

## P6: TF / Odom / SLAM Dry-Run

Goal: start SLAM only; no Nav2 motor control.

Preconditions: `/scan`, `/odom`, `/tf`, and `/tf_static` stable.

Commands: use a real-robot SLAM launch with `use_sim_time=false`.

Acceptance: `/map` is published; TF chain remains connected; robot can be moved manually or pushed slowly if safe and motors are disabled.

Failure logs: SLAM logs, TF graph, `/scan`, `/odom`, `/map` topic info.

Movement allowed: NO autonomous movement.

## P7: Nav2 Dry-Run

Goal: Nav2 receives map, odom, scan, and TF, but cannot move motors.

Preconditions: P6 complete.

Command concept: configure Nav2 to output `/cmd_vel_nav`, with motor path disconnected or blocked by safety chain.

Acceptance: Nav2 lifecycle active, costmaps valid, planner/controller produce commands only on blocked/safe topic.

Failure logs: Nav2 logs, lifecycle states, costmaps, command topics.

Movement allowed: NO.

## P8: Raised-Wheel First Motion

Goal: validate safety chain and base movement with wheels off the ground.

Preconditions: hardware estop, software estop, deadman, speed limiter, command timeout tested.

Acceptance: low speed command moves wheels; estop/deadman/timeout stop wheels; no raw `/cmd_vel_nav` path reaches motor.

Failure logs: command topics, base driver logs, estop test notes.

Movement allowed: wheels raised only.

## P9: Ground Low-Speed Manual Goal

Goal: first real ground motion with conservative limits.

Preconditions: P8 passed.

Limits: max linear <=0.05 m/s, max angular <=0.2 rad/s.

Acceptance: short manual goal succeeds in clear area; operator can stop immediately.

Failure logs: rosbag if safe, Nav2 logs, odom, TF, `/scan`, `/cmd_vel_safe`.

Movement allowed: YES, low speed only.

## P10: Small-Area Exploration

Goal: test exploration in a small controlled area.

Preconditions: P9 passed repeatedly.

Acceptance: explore_lite sends goals through safe chain; robot avoids obstacles; no uncontrolled command bursts.

Failure logs: explore logs, Nav2 logs, map, odom, TF, command topics.

Movement allowed: YES, low speed and small area only.

## P11: Return Home

Goal: validate return-home behavior after short run.

Preconditions: P10 stable.

Acceptance: robot returns through known safe path; stop behavior works if path becomes unsafe.

Failure logs: return-home logs, action result, map, odom, TF.

Movement allowed: YES, low speed only.

## P12: Full Experiment And Data Recording

Goal: run repeatable path planning validation.

Preconditions: all previous stages passed.

Acceptance: repeatable startup, mapping, navigation, exploration, return home, emergency stop, and log export.

Failure logs: full experiment package, selected rosbag topics, CPU/RAM/temperature.

Movement allowed: YES under written test procedure.

