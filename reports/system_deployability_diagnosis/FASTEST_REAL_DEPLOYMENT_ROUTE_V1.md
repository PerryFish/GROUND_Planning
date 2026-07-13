# Fastest Real Deployment Route V1

FASTEST_REAL_DEPLOYMENT_ROUTE_V1
fastest_deployment_route=PHASED_SENSOR_ONLY_TO_SLAM_DRY_RUN_TO_NAV2_DRY_RUN_TO_LOW_SPEED_MOTION
direct_v8_18_sim_entrypoint_for_real_robot=NO
recommended_next_stage=RUN_JETSON_QUICK_DEPLOY_READONLY_OR_CREATE_REAL_ROBOT_PROFILE

## Phase 0: Read-Only Interface Confirmation

- Clone code on the robot compute board.
- Source ROS2 Humble and the workspace.
- Check `/scan`, `/odom`, `/tf`, `/tf_static`.
- Do not publish `/cmd_vel`.

## Phase 1: Sensor-Only Profile

- Set `use_sim_time=false`.
- Generate real topic mapping.
- Confirm frame IDs and static transforms.

## Phase 2: SLAM Dry-Run

- Start real LiDAR, odom, TF, and SLAM Toolbox.
- Do not start Nav2 active control.
- Do not let the vehicle move automatically.

## Phase 3: Nav2 Dry-Run

- Remap Nav2 output to `/cmd_vel_nav`.
- Keep the safety chain blocking physical motor input.
- Confirm `/plan`, costmaps, lifecycle active, and command generation without motion.

## Phase 4: Raised-Wheel Low-Speed Test

- Limit speed to 0.05 m/s.
- Hardware E-stop and deadman must be active.
- Test only short intervals.

## Phase 5: Ground Short-Distance Manual Goal

- Run one short NavigateToPose goal in a clear area.
- Record `/scan`, `/odom`, `/tf`, `/map`, `/plan`, `/cmd_vel_nav`, `/cmd_vel_safe`, and final base command.

## Phase 6: Small-Area Exploration

- Use bounded exploration parameters.
- Keep operator supervision and emergency stop ready.

## Phase 7: Return Home

- Test return-home only after manual goal and small-area exploration are stable.

The fastest deployable path is not directly running the V8.18 simulation entrypoint. It is generating a real profile and validating it in stages.
