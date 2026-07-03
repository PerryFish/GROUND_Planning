# A6 Stage A/C Quick Validation

Generated: 2026-06-30T16:49:00+08:00

## Commands Executed

- `bash scripts/probe_gazebo_ros_factory_v4.sh`
- `bash scripts/probe_gazebo_factory_variants_v4.sh`
- `bash scripts/run_tb3_staged_visual_core_v3.sh`

`probe_spawn_tb3_v4.sh` was not executed because `/spawn_entity` did not pass in A2/A3.

## Results

gazebo_factory_probe_v4=FAIL
spawn_tb3_v4=NOT_RUN
staged_visual_core_v3=FAIL
failed_stage=A
next_allowed_step=FIX_STAGE_A

## Evidence

A2 summary:

- `gzserver_alive=FAIL`
- `gazebo_node=FAIL`
- `spawn_entity_service=FAIL`
- `delete_entity_service=FAIL`
- `clock_topic=FAIL`
- `getifaddrs_error=YES`
- `fastdds_shm_error=NO`

A3 summary:

- `variant_1_gzserver_plugins=FAIL`
- `variant_2_gazebo_plugins=FAIL`
- `variant_3_gazebo_ros_launch=FAIL`
- `best_factory_variant=NONE`

Staged core summary:

- `stage_A_gazebo_factory_gui=FAIL`
- `stage_A_factory_ros=FAIL`
- `gazebo_gui_optional=FAIL`
- `stage_B_robot_state_publisher=FAIL`
- `stage_C_spawn_turtlebot3=FAIL`
- `stage_D_slam=FAIL`
- `stage_E_nav2=FAIL`

## Interpretation

The current Codex execution sandbox blocks Gazebo network interface discovery:

`getifaddres: Operation not permitted`

Because Gazebo exits before ROS factory services are exposed, this environment cannot validate `/spawn_entity`. The scripts are ready for host Ubuntu GUI terminal validation, where the process is not under the same network namespace restriction.
