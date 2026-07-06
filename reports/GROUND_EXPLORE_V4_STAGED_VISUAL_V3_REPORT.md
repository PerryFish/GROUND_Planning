# Ground Explore V4 Staged Visual v3 Report

Generated: 2026-06-30

## 1. Current Problem

Gazebo can open, but planning/explore does not execute. The important distinction is that a visible Gazebo window does not prove TurtleBot3 was spawned, `/odom` exists, TF is connected, SLAM is publishing `/map`, or Nav2 lifecycle is active.

## 2. T0 Live Gazebo/ROS Graph Audit

The current Codex shell cannot authoritatively query the live ROS graph because ROS CLI calls fail with socket permission errors. Recent logs still show the real planning blocker:

```text
Timed out waiting for transform from base_link to odom
Invalid frame ID "odom" passed to canTransform
```

Recovered T0 status:

gazebo_window_open_likely=YES
gazebo_ros_node=UNKNOWN
spawn_entity_service=UNKNOWN
turtlebot_spawned_by_nodes=UNKNOWN
robot_description_topic=UNKNOWN
joint_states_topic=UNKNOWN
scan_topic=UNKNOWN
odom_topic=UNKNOWN
tf_map_base=UNKNOWN
planning_blocked_by=tf

## 3. T1 Official Launch Structure

`tb3_simulation_launch.py` starts Gazebo, `robot_state_publisher`, `spawn_entity`, SLAM, and Nav2 in one launch flow. That can let Nav2 lifecycle start before `/odom` and `odom -> base_footprint` TF are ready.

Audited files exist:

tb3_simulation_launch_exists=PASS
navigation_launch_exists=PASS
slam_launch_exists=PASS
waffle_model_exists=PASS
turtlebot3_urdf_or_xacro_exists=PASS

## 4. T2 Staged Visual Core v3

Created:

- `launch/robot_state_publisher_tb3_waffle_v3.launch.py`
- `scripts/run_tb3_staged_visual_core_v3.sh`

The staged startup order is:

Stage A: Gazebo factory GUI and `/spawn_entity`
Stage B: `robot_state_publisher` and `/robot_description`
Stage C: spawn TurtleBot3 and verify `/scan`, `/odom`, `/joint_states`, `/tf`
Stage D: start SLAM and verify `/map`, `map -> odom`
Stage E: start Nav2 and verify lifecycle plus `/navigate_to_pose`

The script preserves real `HOME`, `DISPLAY`, `XAUTHORITY`, and `XDG_RUNTIME_DIR`, but stores ROS/Gazebo logs under `test-log/latest`.

## 5. T3 Staged Visual Core v3 Result

Executed:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4
bash scripts/run_tb3_staged_visual_core_v3.sh
```

Result in the current restricted shell:

stage_A_gazebo_factory_gui=FAIL
gzserver_alive=FAIL
gzclient_alive=FAIL
gazebo_node=FAIL
spawn_entity_service=FAIL
staged_visual_core_v3=FAIL
failed_stage=A

Stage A log:

```text
getifaddres: Operation not permitted
Unable to get local interface addresses
```

This is the current shell limitation, not a valid host GUI terminal result. The host GUI terminal should run the same staged script.

## 6. T4 RViz RobotModel

Created:

- `scripts/run_rviz_staged_visual_v3.sh`

Not executed because Stage A failed. RViz should only start after `robot_description`, `joint_states`, `/map`, `/scan`, and `map -> base_footprint` are valid.

## 7. T5 Manual Goal

Created:

- `scripts/run_manual_goal_staged_visual_v3.sh`

Not executed because staged visual core did not reach Nav2 lifecycle active and `/navigate_to_pose`.

## 8. T6 explore_lite

Created:

- `scripts/run_m_explore_staged_visual_v3.sh`

Not executed because manual goal did not pass. explore_lite must remain gated behind a passing manual goal.

## 9. Closure Status

是否真正解决 spawn_entity=NO
是否真正解决 /odom=NO
是否真正解决 map -> odom -> base=NO
是否真正解决 RViz 看不到车=NO
是否真正解决 Nav2 lifecycle=NO

Current smallest unclosed link:

Stage A Gazebo factory GUI must provide `/gazebo` and `/spawn_entity` in the host GUI terminal. Without that, TurtleBot3 cannot be spawned, `/odom` cannot appear, TF cannot connect, and Nav2/RViz/explore must not start.

## 10. Next Step

Run Terminal 1 in the host Ubuntu GUI terminal:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4
bash scripts/run_tb3_staged_visual_core_v3.sh
```

If it passes Stage A/B/C/D/E, then run RViz:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4
bash scripts/run_rviz_staged_visual_v3.sh
```

Then manual goal:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4
bash scripts/run_manual_goal_staged_visual_v3.sh
```

Then explore_lite:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4
bash scripts/run_m_explore_staged_visual_v3.sh
```

## 11. Four-Terminal Commands

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4
bash scripts/run_tb3_staged_visual_core_v3.sh
```

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4
bash scripts/run_rviz_staged_visual_v3.sh
```

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4
bash scripts/run_manual_goal_staged_visual_v3.sh
```

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4
bash scripts/run_m_explore_staged_visual_v3.sh
```
