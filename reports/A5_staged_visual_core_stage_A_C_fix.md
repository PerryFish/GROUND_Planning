# A5 Staged Visual Core Stage A/C Fix

Generated: 2026-06-30T16:49:00+08:00

modified_file=/home/nuaa/ZHY/Ground_Explore_v4/scripts/run_tb3_staged_visual_core_v3.sh

## Changes

- Stage A no longer treats `gzclient` as a hard failure.
- Stage A hard pass is now:
  - `gzserver_alive=PASS`
  - `gazebo_node=PASS`
  - `spawn_entity_service=PASS`
  - `clock_topic=PASS`
- `gzclient` is recorded as `gazebo_gui_optional=PASS/FAIL`.
- If ROS factory services are available but `gzclient` fails, Stage A reports `stage_A_gazebo_factory_gui=PASS_HEADLESS_FACTORY`.
- Stage A defaults to gzserver-only factory launch:
  - `gzserver --verbose -s libgazebo_ros_init.so -s libgazebo_ros_factory.so /opt/ros/humble/share/nav2_bringup/worlds/world_only.model`
- Stage C records:
  - `stage_C_spawn_method=nav2_waffle_model`
  - `spawn_success=PASS/FAIL`
- If Stage A or Stage C fails, later SLAM/Nav2 stages are not started.

## Rationale

The prior Stage A conflated three different states: Gazebo server alive, Gazebo ROS factory available, and GUI client alive. The corrected logic uses `/gazebo`, `/spawn_entity`, and `/clock` as the hard ROS factory gate. This prevents a `gzclient` GUI failure from blocking TurtleBot3 spawn when `gzserver` and Gazebo ROS factory are usable.

stage_A_hard_gate=gzserver+/gazebo+/spawn_entity+/clock
gzclient_hard_gate=NO
stage_C_spawn_method=nav2_waffle_model
stops_before_slam_nav2_when_stage_A_or_C_fails=YES
