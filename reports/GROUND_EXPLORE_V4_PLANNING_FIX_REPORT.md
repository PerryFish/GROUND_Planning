# GROUND_EXPLORE_V4 Planning Fix Report

Generated: 2026-06-29T16:30:00+08:00

## Problem

Previous smoke artifacts showed the base launch could start far enough to load Nav2, SLAM Toolbox, Gazebo, and TurtleBot3-related nodes, but exploration planning did not close:

- no reliable manual `NavigateToPose` baseline;
- no confirmed Nav2 plan;
- no confirmed nonzero `/cmd_vel` from Nav2 goal execution;
- no confirmed odom movement from planning;
- no confirmed `explore_lite` frontier generation or goal send.

This round focused on separating the planning chain into:

1. Gazebo/SLAM/Nav2 core process survival.
2. Nav2 lifecycle, TF, costmap, use_sim_time, and action availability.
3. Manual Nav2 goal baseline.
4. `explore_lite` frontier and goal flow.

## Scripts Added or Modified

Added:

- `/home/nuaa/ZHY/Ground_Explore_v4/scripts/diagnose_planning_chain.sh`
- `/home/nuaa/ZHY/Ground_Explore_v4/scripts/test_nav2_manual_goal.sh`
- `/home/nuaa/ZHY/Ground_Explore_v4/scripts/trace_explore_goal_flow.sh`
- `/home/nuaa/ZHY/Ground_Explore_v4/scripts/run_planning_fix_validation_300s.sh`
- `/home/nuaa/ZHY/Ground_Explore_v4/scripts/activate_nav2_if_needed.sh`
- `/home/nuaa/ZHY/Ground_Explore_v4/scripts/test_cmd_vel_to_gazebo.sh`

Modified:

- `/home/nuaa/ZHY/Ground_Explore_v4/scripts/run_tb3_nav2_slam.sh`
- `/home/nuaa/ZHY/Ground_Explore_v4/scripts/run_m_explore.sh`

Key changes:

- `run_tb3_nav2_slam.sh` now defaults to `GROUND_EXPLORE_HEADLESS=1`.
- `run_tb3_nav2_slam.sh` passes `use_rviz:=False` to `tb3_simulation_launch.py`, so RViz is no longer part of the core bringup process.
- `run_m_explore.sh` supports `GROUND_EXPLORE_DEBUG_LOG=1` and can use `config/explore_lite_ground_v4.yaml` if later added.
- New diagnostics always begin with core process checks for Gazebo, SLAM Toolbox, and `controller_server`.

## P1 Planning Chain Diagnosis

Latest file:

`/home/nuaa/ZHY/Ground_Explore_v4/test-log/latest/planning_chain_diagnosis.md`

Result table:

```text
core_processes_alive=FAIL
map_topic=PASS
map_streaming=FAIL
slam_toolbox_ready_by_map=FAIL
scan_topic=PASS
odom_topic=PASS
tf_map_odom=FAIL
tf_odom_base=FAIL
nav2_lifecycle_active=FAIL
navigate_to_pose_action=FAIL
global_costmap=PASS
local_costmap=PASS
cmd_vel_topic=PASS
frontier_topic=FAIL
explore_node=FAIL
use_sim_time_consistent=FAIL
explore_costmap_topic_match=FAIL
explore_action_name_match=FAIL
robot_base_frame_match=FAIL
high_risk_mismatch=YES
high_risk_frame_mismatch=YES
```

Interpretation:

- Some topics appeared transiently during bringup.
- Core processes were no longer alive when diagnostics ran.
- Because core processes were down, topic presence is not enough to claim a valid planning graph.
- `use_sim_time`, `costmap_topic`, `robot_base_frame`, and action-client matching could not be validated against a running `explore_lite` node.

## P2 Nav2 Manual Goal Result

Latest file:

`/home/nuaa/ZHY/Ground_Explore_v4/test-log/latest/nav2_manual_goal_test.md`

```text
core_processes_alive=FAIL
use_sim_time_consistent=FAIL
navigate_to_pose_action=FAIL
manual_goal_generation_method=FAIL
manual_goal_pose=NONE
manual_goal_accepted=FAIL
nav2_plan_seen=FAIL
cmd_vel_nonzero_seen=FAIL
odom_moved_distance_m=0
nav2_manual_goal_result=FAIL
```

Manual goal was not sent. The script correctly stopped before sending an invalid goal because Gazebo/SLAM/Nav2 core processes were not alive.

## P3 explore_lite Goal Flow

Latest file:

`/home/nuaa/ZHY/Ground_Explore_v4/test-log/latest/explore_goal_flow_trace.md`

```text
core_processes_alive=FAIL
use_sim_time_consistent=FAIL
explore_node=FAIL
frontier_generated=FAIL
frontier_count_observed=unknown
selected_goal_logged=FAIL
navigate_action_client_connected=FAIL
explore_costmap_topic_match=FAIL
robot_base_frame_match=FAIL
explore_goal_sent=FAIL
explore_goal_accepted=FAIL
rejected_goal_pose=NONE
rejected_goal_costmap_state=NONE
cmd_vel_after_explore=FAIL
odom_moved_after_explore_m=0
debug_log_used=NO
m_explore_patch=NO
```

No valid `explore_lite` goal-flow conclusion can be made until the base Nav2/Gazebo/SLAM runtime stays alive.

## use_sim_time

Result:

```text
use_sim_time_consistent=FAIL
```

This is not yet a parameter mismatch proof. It failed because required nodes were not alive for parameter reads.

## explore_lite Node Info

Result:

```text
explore_costmap_topic_match=FAIL
explore_action_name_match=FAIL
robot_base_frame_match=FAIL
```

These failed because `explore_lite` was not running and no node info could be inspected. No parameter override was applied yet because the prerequisite running graph is absent.

## Rejected Goal / Costmap State

```text
rejected_goal_pose=NONE
rejected_goal_costmap_state=NONE
```

No goal was sent and no rejected goal was observed.

## Nav2 allow_unknown

```text
nav2_allow_unknown=NOT_CHECKED
```

Branch C was not entered because neither manual Nav2 goal nor explore-generated goal reached rejection/abort analysis.

## Fix Applied

The initial P5 run showed RViz exiting caused launch shutdown. This was fixed by removing RViz from the core bringup:

```bash
ros2 launch nav2_bringup tb3_simulation_launch.py slam:=True headless:=True use_rviz:=False
```

This is implemented in `scripts/run_tb3_nav2_slam.sh`.

## Remaining Root Cause

After disabling RViz in core bringup, `gzserver` still exits almost immediately:

```text
gzserver -s libgazebo_ros_init.so -s libgazebo_ros_factory.so /opt/ros/humble/share/nav2_bringup/worlds/world_only.model
getifaddres: Operation not permitted
process has died [exit code 255]
```

Then `spawn_entity.py` fails:

```text
Service /spawn_entity unavailable. Was Gazebo started with GazeboRosFactory?
Spawn service failed. Exiting.
```

So the current minimum unclosed link is:

```text
gzserver does not remain alive -> /spawn_entity unavailable -> TurtleBot3 not spawned -> no valid odom/scan/costmap/goal execution -> no explore loop
```

## 300s Planning Validation

Latest file:

`/home/nuaa/ZHY/Ground_Explore_v4/test-log/latest/planning_fix_validation_300s_summary.md`

```text
core_processes_alive=FAIL
nav2_manual_goal_result=FAIL
navigate_to_pose_action=FAIL
nav2_plan_seen=FAIL
cmd_vel_nonzero_seen=FAIL
manual_goal_odom_moved_distance_m=0
explore_node=FAIL
frontier_generated=FAIL
explore_goal_sent=FAIL
explore_goal_accepted=FAIL
explore_cmd_vel_nonzero_seen=FAIL
explore_odom_moved_distance_m=0
planning_fix_validation_300s=FAIL
```

The validation stopped early because the core process set was not alive after launch.

## Source Patch Status

```text
m_explore_patch=NO
nav2_param_patch=NO
```

No m-explore source changes were made. No Nav2 parameter override was added because the current failure is before planner/controller/explore semantics.

## PASS / FAIL Table

```text
core_processes_alive=FAIL
nav2_lifecycle_active=FAIL
map_topic=PASS
map_streaming=FAIL
slam_toolbox_ready_by_map=FAIL
scan_topic=PASS
odom_topic=PASS
tf_map_odom=FAIL
tf_odom_base=FAIL
use_sim_time_consistent=FAIL
explore_costmap_topic_match=FAIL
explore_action_name_match=FAIL
robot_base_frame_match=FAIL
navigate_to_pose_action=FAIL
nav2_manual_goal_result=FAIL
frontier_generated=FAIL
explore_goal_sent=FAIL
explore_goal_accepted=FAIL
planning_fix_validation_300s=FAIL
```

## Next Step

Run the fixed headless core bringup in a normal terminal where `gzserver` can create the required network/interface resources:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/run_tb3_nav2_slam.sh
```

Then, in a second terminal:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/diagnose_planning_chain.sh
cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/test_nav2_manual_goal.sh
```

Only after manual Nav2 goal passes should `explore_lite` be debugged:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4 && GROUND_EXPLORE_DEBUG_LOG=1 bash scripts/run_m_explore.sh
cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/trace_explore_goal_flow.sh
```

## Three-Terminal Manual Run

Terminal 1:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/run_tb3_nav2_slam.sh
```

Terminal 2:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/run_m_explore.sh
```

Terminal 3:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/run_rviz.sh
```
