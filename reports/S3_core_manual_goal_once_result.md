# S3 Core Manual Goal Once Result

Generated: 2026-06-30T11:47:30+08:00

## Run

Executed:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4
bash scripts/run_core_manual_goal_once.sh
```

Latest run:

```text
run_id=20260630_114302_core_manual_goal
```

## Result Summary

```text
startup_summary_found=PASS
launch_pid_alive=PASS
gazebo_node=FAIL
turtlebot_spawned=FAIL
scan_topic=PASS
odom_topic=PASS
tf_topic=PASS
map_topic=PASS
slam_toolbox_node=PASS
controller_server_node=PASS
planner_server_node=PASS
bt_navigator_node=PASS
navigate_to_pose_action=FAIL
nav2_managed_nodes_active=FAIL
startup_status_raw=FAIL
startup_status_override=NONE
core_runtime_ready=FAIL
nav2_manual_goal_result=NOT_RUN
```

## Key Evidence

The previous `pgrep controller_server` false failure is fixed. The current failure is now a real runtime readiness failure in this Codex run:

```text
gzserver process has died, exit code 255
spawn_entity: Spawn service failed
gazebo_node=FAIL
navigate_to_pose_action=FAIL
nav2_managed_nodes_active=FAIL
```

Manual goal was not sent because the single-run gate correctly blocked it.

## S3 Decision

manual_goal_sent=NO
manual_goal_accepted=NOT_RUN
nav2_plan_seen=NOT_RUN
cmd_vel_nonzero_seen=NOT_RUN
odom_moved=NOT_RUN
allow_explore_lite=NO
root_cause=Core runtime is not ready in the single-run window: Gazebo node/action/lifecycle failed after gzserver exit 255.
