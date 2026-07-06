# Real Robot Deployment Roadmap V1

## P0: Simulation Stable Version Freeze

| field | content |
|---|---|
| goal | Preserve V8.14 as the reproducible Gazebo baseline |
| input_conditions | Current stable scripts, config, reports, and test-log remain unchanged |
| command_draft | `cd /home/nuaa/ZHY/Ground_Explore_v4 && git status --short && bash -n scripts/host_run_persistent_interactive_rviz_return_home_v8_14.sh` |
| acceptance_metrics | Stable entrypoint documented; no algorithm edits; sim profile named explicitly |
| logs_to_collect_on_failure | `git status --short`, missing file list, shell syntax output |
| real_robot_motion_allowed | NO |

## P1: Real Interface Audit And Topic Mapping

| field | content |
|---|---|
| goal | Define real chassis, sensor, topic, frame, and safety contract |
| input_conditions | Chassis model, LiDAR model, base driver, network plan, E-stop design |
| command_draft | `cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/audit_real_robot_readiness_v1.sh` |
| acceptance_metrics | Mapping table covers `/scan`, `/odom`, `/tf`, `/tf_static`, `/cmd_vel`, `/map`, optional `/imu`; missing items are tracked |
| logs_to_collect_on_failure | `reports/REAL_ROBOT_READINESS_DRY_RUN_AUDIT_V1.md`, driver launch logs |
| real_robot_motion_allowed | NO |

## P2: Sensor-Only Bringup

| field | content |
|---|---|
| goal | Start LiDAR, odom, robot_state_publisher, static TF, and optional IMU without motor motion |
| input_conditions | Motor output disabled or robot lifted; real sensor launch available |
| command_draft | `ros2 launch <real_robot_pkg> sensor_only.launch.py use_sim_time:=false` |
| acceptance_metrics | `/scan` and `/odom` publish at expected hz; `/tf_static` includes laser mount; no nonzero motor command |
| logs_to_collect_on_failure | ros2 topic list/info/hz, sensor driver logs, TF echo output |
| real_robot_motion_allowed | NO |

## P3: TF / Odom / SLAM Validation

| field | content |
|---|---|
| goal | Validate frame tree, odom scale, and SLAM map generation |
| input_conditions | P2 passed; safe manual pushing or very low-speed teleop available |
| command_draft | `ros2 launch slam_toolbox online_async_launch.py use_sim_time:=false params_file:=config/slam_toolbox_real.yaml` |
| acceptance_metrics | `map->odom` appears; odom displacement matches measured movement; map is stable in a small loop |
| logs_to_collect_on_failure | rosbag2 for `/scan /odom /tf /tf_static /map`, SLAM logs, odom calibration notes |
| real_robot_motion_allowed | LIMITED_MANUAL_OR_PUSH_ONLY |

## P4: Nav2 Dry Run, No Real Cmd Vel

| field | content |
|---|---|
| goal | Prove Nav2 plans with real sensors while physical base does not receive Nav2 commands |
| input_conditions | P3 passed; Nav2 real dry-run params exist; `/cmd_vel` remapped to non-actuating topic |
| command_draft | `ros2 launch <real_robot_pkg> nav2_dry_run.launch.py cmd_vel_out:=/cmd_vel_nav2_dry_run use_sim_time:=false` |
| acceptance_metrics | Nav2 lifecycle active; `/plan` produced; `/cmd_vel_nav2_dry_run` may publish; physical `/cmd_vel` to base remains zero/disconnected |
| logs_to_collect_on_failure | Nav2 logs, lifecycle states, costmap topics, TF errors, dry-run audit report |
| real_robot_motion_allowed | NO |

## P5: Low-Speed Manual Goal

| field | content |
|---|---|
| goal | Execute a short Nav2 goal under active safety chain |
| input_conditions | Hardware E-stop tested; mux/deadman/collision monitor active; empty area |
| command_draft | `ros2 action send_goal /navigate_to_pose nav2_msgs/action/NavigateToPose '<short_goal_yaml>'` |
| acceptance_metrics | Robot moves below configured speed; stops at goal; E-stop and teleop override work |
| logs_to_collect_on_failure | rosbag2, `/cmd_vel*`, mux diagnostics, base driver logs, Nav2 result |
| real_robot_motion_allowed | YES_LOW_SPEED |

## P6: Small-Range Exploration

| field | content |
|---|---|
| goal | Run explore_lite in a bounded, obstacle-controlled area |
| input_conditions | P5 passed repeatedly; keepout/bounds defined; operator present |
| command_draft | `ros2 run explore_lite explore --ros-args --params-file config/explore_lite_real_low_speed.yaml` |
| acceptance_metrics | Frontier goals are reasonable; robot avoids obstacles; progress watchdog does not false-trigger repeatedly |
| logs_to_collect_on_failure | explore logs, frontier markers, Nav2 plans, costmaps, rosbag2 |
| real_robot_motion_allowed | YES_LOW_SPEED_BOUNDED |

## P7: Return Home

| field | content |
|---|---|
| goal | Return from a nearby explored pose to the validated starting/home pose |
| input_conditions | P6 passed; home pose recorded from valid TF after SLAM/localization startup |
| command_draft | `python3 scripts/return_home_nav2_v8_14.py --run-dir <run_dir> --home-json <home_pose.json> --base-frame <real_base_frame> --timeout-sec 120 --distance-tolerance 0.30 --output-json <out.json> --output-md <out.md>` |
| acceptance_metrics | Path is safe; robot reaches tolerance; command can be canceled; no collision monitor events |
| logs_to_collect_on_failure | return-home JSON/MD, Nav2 result, costmaps, TF, rosbag2 |
| real_robot_motion_allowed | YES_LOW_SPEED_BOUNDED |

## P8: Full Unknown-Environment Exploration

| field | content |
|---|---|
| goal | Run autonomous unknown-environment exploration with safety and logging |
| input_conditions | P7 passed; environment risk reviewed; E-stop operator present; battery/network stable |
| command_draft | `ros2 launch <real_robot_pkg> real_explore_active.launch.py profile:=low_speed_recorded` |
| acceptance_metrics | Coverage grows; no unsafe goals; no uncontrolled cmd_vel; successful stop/return policy |
| logs_to_collect_on_failure | complete rosbag2, all run reports, CPU/network/battery logs, operator notes |
| real_robot_motion_allowed | YES_SUPERVISED |

## P9: Data Recording And Paper Metrics

| field | content |
|---|---|
| goal | Produce repeatable experiment data and metrics for reporting |
| input_conditions | P8 stable in multiple runs |
| command_draft | `ros2 bag record /scan /odom /tf /tf_static /map /cmd_vel /cmd_vel_nav2 /plan /global_costmap/costmap /local_costmap/costmap /explore/frontiers` |
| acceptance_metrics | Metrics include coverage, path length, exploration time, recovery count, return-home success, safety stop count |
| logs_to_collect_on_failure | rosbag2 metadata, metric scripts output, run summary, system monitor logs |
| real_robot_motion_allowed | YES_SUPERVISED |
