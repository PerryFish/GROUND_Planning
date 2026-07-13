# Ground Explore V4 E1 explore_lite Build/Source Fix

Generated: 2026-06-29T16:43:40+08:00

## Result

install_setup_before=PASS
install_setup_before_usable_for_explore_lite=FAIL
colcon_build_explore_lite=PASS
install_setup_after=PASS
explore_lite_pkg_visible=PASS
explore_lite_launch_visible=PASS
explore_lite_prefix=/home/nuaa/ZHY/Ground_Explore_v4/ros2_ws/install/explore_lite
build_root_cause=Ground_Explore_v4/ros2_ws/src was empty, so the existing install/setup.bash did not overlay explore_lite. Network clone was unavailable, so a local read-only m-explore-ros2 source copy was copied into v4 and rebuilt.

## Actions

- Verified `ros2_ws/install/setup.bash` existed before the fix but did not provide `explore_lite`.
- Found `ros2_ws/src` empty.
- `git clone https://github.com/robo-friends/m-explore-ros2.git` failed due network connection failure.
- Copied existing local source into `/home/nuaa/ZHY/Ground_Explore_v4/ros2_ws/src/m-explore-ros2`.
- Ran `rosdep install --from-paths src --ignore-src -r -y`.
- Ran `colcon build --symlink-install --packages-up-to explore_lite --event-handlers console_direct+`.

## Verification

```text
2 packages finished: explore_lite_msgs, explore_lite
ros2 pkg prefix explore_lite -> /home/nuaa/ZHY/Ground_Explore_v4/ros2_ws/install/explore_lite
ros2 launch explore_lite explore.launch.py --show-args -> PASS
```

## Note

The copied source tree in v4 does not contain an independent `.git` directory. The debug package records this explicitly and still exports the package/launch/config/CMake manifest.
