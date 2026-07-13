# GROUND_EXPLORE_V4 Odom Costmap Explore Fix Report

Generated: 2026-06-30T10:58:00+08:00

## Problem

Current host startup is no longer a total Gazebo/core failure. The user-provided summary showed Gazebo, TurtleBot3 spawn, diff drive, SLAM, Nav2 lifecycle, `/scan`, `/tf`, `/map`, and `/navigate_to_pose` mostly passing, but `odom_topic=FAIL` and `costmap_out_of_bounds_warning=YES` blocked the next tests.

## O0 Startup State

Host startup snapshot:

```text
launch_pid_alive=PASS
gazebo_node=PASS
turtlebot_spawned=PASS
diff_drive_cmd_vel_subscribed=PASS
odom_published=PASS
odom_tf_published=PASS
scan_topic=PASS
odom_topic=FAIL
tf_topic=PASS
tf_static_topic=PASS
map_topic=PASS
navigate_to_pose_action=PASS
nav2_managed_nodes_active=PASS
costmap_out_of_bounds_warning=YES
explore_lite_install_usable=PASS
```

## O1 Odom Truth

`/odom` is not proven truly failed. The host log proves:

```text
Advertise odometry on [/odom]
Publishing odom transforms between [odom] and [base_footprint]
```

Codex live `ros2 topic` calls were unreliable because of sandbox socket restrictions. The old `/odom` check was therefore treated as a false-negative candidate and fixed.

## O2 Startup Script Fix

Modified:

- `scripts/run_tb3_nav2_slam.sh`

New fields:

- `odom_topic_listed`
- `odom_has_publisher`
- `odom_echo_once`
- `odom_streaming`
- `odom_tf_valid`
- `odom_echo_qos_or_timeout_issue`

New valid startup states:

- `PASS`
- `PARTIAL_WITH_COSTMAP_WARNING`
- `FAIL`

When the host run has all core fields PASS and only costmap bounds warning remains, the fixed script should report:

```text
tb3_nav2_slam_startup=PARTIAL_WITH_COSTMAP_WARNING
```

## O3 Costmap Bounds

Costmap warning remains unresolved:

```text
Robot is out of bounds of the costmap
Sensor origin at (-2.06, -0.50) is out of map bounds (0.00, 0.00) to (4.98, 4.98)
```

It is unknown whether this is transient or blocking until manual goal is run against the host-success core.

## O4 Manual Goal

Not run in Codex sandbox because the sandbox post-patch rerun did not preserve the host-success core.

## O5 Minimal Fix

No Nav2 parameter patch was applied. No m-explore source patch was applied.

`scripts/export_ground_debug_package.sh` was repaired to write a temporary archive under `/tmp`, verify it is non-empty, and then replace `latest_ground_explore_debug_package.tar.gz`. This prevents a failed tar command from leaving a 0 byte debug package.

## O6 Explore Lite

Not run. It must wait until manual goal passes.

## O7 Short Validation

Not run. It must wait until fixed startup and manual goal pass.

## Total Table

```text
odom_detection_script_fix=PASS
debug_package_export_fix=PASS
explore_lite_install_usable=PASS
host_core_total_failure=NO
costmap_bounds_status=UNKNOWN_BLOCKING
manual_goal=NOT_RUN
explore_lite=NOT_RUN
short_validation_90s=NOT_RUN
m_explore_patch=NO
nav2_param_patch=NO
```

## Current Minimum Unclosed Link

Run the fixed startup script from the normal host terminal and confirm it reports `PASS` or `PARTIAL_WITH_COSTMAP_WARNING`. Then run manual goal to determine whether the costmap bounds warning is transient or blocks planning.

## Next Commands

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4 && GROUND_EXPLORE_CLEAN_GAZEBO_PATH=1 bash scripts/run_tb3_nav2_slam.sh
```

If it reports `PASS` or `PARTIAL_WITH_COSTMAP_WARNING`:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/test_nav2_manual_goal.sh
```

If manual goal passes:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/run_m_explore.sh && sleep 15 && bash scripts/trace_explore_goal_flow.sh
```
