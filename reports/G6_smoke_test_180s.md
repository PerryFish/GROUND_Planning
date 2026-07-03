# G6 Smoke Test 180s

Generated: 2026-06-29T15:38:00+08:00

## Command

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4
bash scripts/run_smoke_test_180s.sh
```

## Actual Log Directory

```text
latest=/home/nuaa/ZHY/Ground_Explore_v4/test-log/latest
summary=/home/nuaa/ZHY/Ground_Explore_v4/test-log/latest/smoke_test_180s_summary.md
topic_check=/home/nuaa/ZHY/Ground_Explore_v4/test-log/latest/topic_check.md
```

## Result Matrix

```text
nav2_launch=FAIL
slam_map_topic=FAIL
odom_topic=FAIL
scan_topic=FAIL
explore_node=FAIL
frontier_topic=FAIL
navigate_to_pose_action=FAIL
cmd_vel_nonzero_seen=FAIL
odom_moved_distance_m=0
map_received=FAIL
smoke_test_180s=FAIL
```

## PID Evidence

- `tb3_nav2_slam.pid` was created, but the recorded launch process was not running by summary time.
- `m_explore.pid` was not created because `explore_lite` was unavailable.

## Topic, Action, Node Check

`topic_check.md` was generated, but ROS graph inspection failed in this Codex sandbox:

```text
PermissionError: [Errno 1] Operation not permitted
```

This occurred while ROS2 CLI attempted to create/connect sockets for node/topic/action inspection.

## Launch Log Evidence

The launch log shows the first run was fixed away from `/home/nuaa/.ros/log` by setting `ROS_LOG_DIR`, but the runtime still cannot create DDS sockets in the sandbox:

```text
getifaddrs: Operation not permitted
Error creating socket: Operation not permitted
User transport failed to register.
```

## Root Causes

1. `m-explore-ros2` was not cloned because GitHub network access failed.
2. `ros-humble-turtlebot3-gazebo` is missing and sudo apt is blocked by `no new privileges`.
3. Current Codex sandbox blocks network/socket operations required by ROS2 DDS and ROS2 CLI graph tools.
4. RViz cannot connect to the current X display.

## Fixes Applied During G6

- Wrapped ROS setup sourcing with temporary `set +u` to avoid unbound variable exits under `set -u`.
- Exported `ROS_LOG_DIR`, `ROS_HOME`, and child-process `HOME` into `test-log/latest` so ROS/Gazebo/RViz do not write outside v4.
- Avoided sourcing an empty v4 install space unless `explore_lite` is actually installed, preventing unrelated overlay contamination.
- Reduced smoke sampling waits for absent topics so failure diagnostics remain bounded.

## Next Manual Run

Run in a normal Ubuntu terminal with network, sudo, and ROS socket access:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4
sudo apt update
sudo apt install -y ros-humble-turtlebot3-gazebo
git clone https://github.com/robo-friends/m-explore-ros2.git ros2_ws/src/m-explore-ros2
cd ros2_ws && source /opt/ros/humble/setup.bash && colcon build --symlink-install --packages-up-to explore_lite
cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/run_smoke_test_180s.sh
```
