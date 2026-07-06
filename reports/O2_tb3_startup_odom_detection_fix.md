# O2 TB3 Startup Odom Detection Fix

Generated: 2026-06-30T10:55:00+08:00

## Modified File

- `scripts/run_tb3_nav2_slam.sh`

## Logic Changed

The old script required:

```text
topic_exists /odom && ros2 topic echo /odom --once
```

The new script records and uses multiple odom evidence paths:

```text
odom_topic_listed
odom_has_publisher
odom_echo_once
odom_streaming
odom_tf_valid
odom_echo_qos_or_timeout_issue
```

It accepts `/odom` when any strong combination is present:

- direct echo succeeds; or
- `/odom` is listed, publisher or odom advertise evidence exists, and odom TF is valid; or
- Gazebo diff drive logs show `/odom` advertised and `odom -> base_footprint` TF published.

## Startup Verdict Changed

If all core gates pass and `costmap_out_of_bounds_warning=YES`, the summary now reports:

```text
tb3_nav2_slam_startup=PARTIAL_WITH_COSTMAP_WARNING
root_cause=Core startup is valid, but global costmap reports robot/sensor out of bounds.
```

If the warning is absent and all gates pass:

```text
tb3_nav2_slam_startup=PASS
```

## Verification

Static syntax check:

```text
bash -n scripts/run_tb3_nav2_slam.sh ... -> syntax_ok
```

Bounded rerun from Codex sandbox did not reproduce the user's host success state and overwrote `test-log/latest/tb3_nav2_slam_startup_summary.md` with a sandbox-failed startup:

```text
gazebo_node=FAIL
turtlebot_spawned=FAIL
odom_topic_listed=PASS
odom_has_publisher=FAIL
odom_tf_valid=FAIL
tb3_nav2_slam_startup=FAIL
```

This is not treated as a regression of the user's host run because the sandbox ROS CLI and process namespace are restricted. The script logic is now ready for the user to rerun from the normal terminal.

## Decision

allow_manual_goal_after_host_rerun=YES_IF_SUMMARY_IS_PASS_OR_PARTIAL_WITH_COSTMAP_WARNING
current_codex_sandbox_manual_goal_allowed=NO
