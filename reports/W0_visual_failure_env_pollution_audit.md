# W0 Visual Failure And Environment Pollution Audit

Generated: 2026-06-30

## Evidence

- The latest user host launch opened Gazebo and RViz, but planning/explore did not proceed and RViz did not show RobotModel.
- Latest logs under `test-log/latest` include FastDDS shared-memory transport errors:
  - `RTPS_TRANSPORT_SHM Error`
  - `Failed init_port fastrtps_port21911: open_and_lock_file failed`
  - `Failed init_port fastrtps_port21923: open_and_lock_file failed`
- Latest logs include `gzserver` death:
  - `process has died ... exit code 255 ... world_only.model`
- Latest logs include spawn instability:
  - `spawn_entity.py Waiting for service /spawn_entity`
  - `spawn_entity.py Calling service /spawn_entity`
- Latest ROS logs include Nav2 lifecycle transition errors:
  - `No transition matching 1 found for current state inactive`
  - `Unable to start transition 1 from current state inactive`
- Latest ROS logs include TF disconnection:
  - `Could not find a connection between 'odom' and 'base_link' because they are not part of the same tree`
  - `Tf has two or more unconnected trees`
- `scripts/env_ground_explore.sh` output and grep evidence show inherited `/home/nuaa/ZHY/A_DWA` paths in `GAZEBO_MODEL_PATH`, `AMENT_PREFIX_PATH`, `CMAKE_PREFIX_PATH`, and `COLCON_PREFIX_PATH`.

## Restored Status

fastdds_shm_error=YES
gzserver_exit_255=YES
spawn_entity_unstable=YES
nav2_lifecycle_transition_error=YES
tf_odom_base_disconnected=YES
rviz_robotmodel_invisible_likely=YES
gazebo_model_path_polluted=YES
a_dwa_ament_pollution=YES

current_root_cause=The visual launch is starting from a polluted ROS/Gazebo environment and FastDDS SHM transport is failing, which destabilizes Gazebo spawn, breaks odom/base TF, prevents Nav2 lifecycle activation, and leaves RViz without a valid RobotModel/TF chain.

## Decision

Do not debug `explore_lite` first. Establish a clean visual runtime baseline with isolated Ground_Explore_v4 environment, FastDDS UDP-only or CycloneDDS transport, stable Gazebo GUI, connected TF, RobotModel in RViz, and active Nav2 lifecycle.
