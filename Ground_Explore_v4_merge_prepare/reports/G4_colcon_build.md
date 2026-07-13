# G4 Colcon Build

Generated: 2026-06-29T15:21:30+08:00

## Commands Executed

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4/ros2_ws
source /opt/ros/humble/setup.bash
colcon build --symlink-install --event-handlers console_direct+
colcon build --symlink-install --packages-up-to explore_lite --event-handlers console_direct+ || true
colcon build --symlink-install --packages-select explore_lite --event-handlers console_direct+ || true
source /home/nuaa/ZHY/Ground_Explore_v4/ros2_ws/install/setup.bash
ros2 pkg list | grep -E "explore|explore_lite|map_merge" || true
ros2 pkg prefix explore_lite || true
ros2 launch explore_lite explore.launch.py --show-args || true
ros2 run explore_lite explore --help || true
```

## Result

```text
colcon_build=FAIL
root_cause=m-explore-ros2 source checkout missing; workspace contains no ROS packages
packages_finished=0
explore_lite_available=NO
explore_lite_launch_available=NO
```

Build output summary:

```text
Summary: 0 packages finished
Package 'explore_lite' specified with --packages-up-to was not found
ignoring unknown package 'explore_lite' in --packages-select
Package 'explore_lite' not found
```

## Diagnosis

- `package.xml` dependencies could not be inspected because `ros2_ws/src/m-explore-ros2` is missing.
- No CMake dependency error occurred; the workspace simply had no source package to build.
- `install/setup.bash` exists only because colcon created an empty install space. This does not mean `explore_lite` built successfully.

## Decision

G4 cannot pass until G2 source checkout succeeds.
