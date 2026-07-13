# Real Robot Deployment Readiness Audit V1

stage=GROUND_EXPLORE_V4_REAL_ROBOT_DEPLOYMENT_READINESS_AUDIT_V1
root=/home/nuaa/ZHY/Ground_Explore_v4
audit_type=STATIC_ONLY
algorithm_modified=NO
gazebo_runtime_test_performed=NO
rviz_runtime_test_performed=NO
real_robot_connected=NO
real_cmd_vel_published=NO

## Executive Conclusion

Current status:

- READY_FOR_SIMULATION_EXPERIMENTS
- NOT_READY_FOR_REAL_ROBOT_ACTIVE_CONTROL
- READY_FOR_REAL_ROBOT_DRY_RUN_AFTER_TOPIC_MAPPING

The current V8.14 line is a stable Gazebo + TurtleBot3 simulation workflow. It should not be directly connected to a real ground robot for active motion. It can be reused as the planning, SLAM, visualization, exploration, and reporting baseline after a real-robot topic/frame/parameter profile is added and validated in dry-run mode.

## Direct Deployment Answer

Can the current code be directly deployed to a real ground robot for path-planning experiments?

NO. The active-control path is still simulation-centered. The main entrypoint starts Gazebo, waits for Gazebo spawn/delete services, launches a TurtleBot3 waffle robot_state_publisher from `/opt/ros/humble/share/nav2_bringup`, uses simulation time, assumes `/scan` and `/odom` are already provided by Gazebo, and sends Nav2 goals that result in `/cmd_vel` output without a real-robot safety chain.

Can it be used for real-robot dry-run after topic mapping?

YES, after the real robot drivers publish the required topics in a controlled, no-motion mode and after a separate dry-run launch isolates Nav2 output from the physical base.

## Static Evidence

| item | observed_status | deployment_meaning |
|---|---|---|
| `scripts/host_run_persistent_interactive_rviz_return_home_v8_14.sh` | Starts Gazebo, robot_state_publisher, SLAM, Nav2, RViz, explore_lite, return_home | Simulation orchestration, not a real-robot bringup |
| `launch/tb3_simulation_center_spawn_v4.launch.py` | Uses `gzserver`, `gzclient`, `gazebo_ros/spawn_entity.py`, TurtleBot3 waffle SDF/URDF | Gazebo-only |
| `launch/robot_state_publisher_tb3_waffle_v3.launch.py` | Loads TurtleBot3 waffle URDF from `/opt/ros/humble` with `use_sim_time=True` | Not a real robot model |
| `config/slam_toolbox_v5_dynamic.yaml` | `use_sim_time: true`, `scan_topic: /scan`, `base_frame: base_link` | Needs real time and frame/topic profile |
| `config/nav2_v5_dynamic_params.yaml` | `robot_radius: 0.22`, `max_vel_x: 0.26`, `obstacle_max_range: 2.5`, `raytrace_max_range: 3.0`, `use_sim_time: True` | TurtleBot3-style defaults, must be calibrated |
| `scripts/emergency_stop_ground_v8_14.sh` | Kills sim/Nav2 processes and publishes zero `/cmd_vel` on fixed domains | Useful for sim cleanup, insufficient as real safety |
| `scripts/monitor_explore_execution_v8_14.py` | Watches `/odom`, `/cmd_vel`, `/plan`, `/map`, frontier markers | Reusable after real odom/noise tuning |
| `scripts/return_home_nav2_v8_14.py` | Sends `/navigate_to_pose` goal to stored map pose | Reusable only with verified home pose and safe path constraints |
| `v8_14_1` files requested by audit | NOT_FOUND for listed v8_14_1 scripts/summary | Documentation should point to V8.14 as stable available baseline |

## Reusable Parts

| module | reuse_level | notes |
|---|---|---|
| SLAM Toolbox | Reusable with changes | Use online async/sync mapping for unknown environments, but set `use_sim_time=false`, real scan topic, real base frame, laser range, and TF tolerance |
| Nav2 | Reusable with changes | Keep architecture; replace robot geometry, velocity, acceleration, controller, costmap, and safety parameters |
| explore_lite | Reusable with tuning | Frontier exploration can work on real 2D LiDAR maps; tune frontier size, progress timeout, planner frequency, and abort conditions |
| watchdog | Partially reusable | Current odom/cmd/path checks are useful; thresholds must account for wheel slip, latency, and real low-speed motion |
| RViz | Reusable | Use as operator visualization, not as a safety mechanism; keep it optional |
| return home | Partially reusable | Must validate home pose, route safety, tolerance, and cancellation behavior |
| logging/reporting | Reusable | Good basis for experiment traceability; add rosbag2 and hardware status logs |

## Not Directly Reusable

| module_or_assumption | reason |
|---|---|
| Gazebo startup and `spawn_entity.py` | Real robots are not spawned in Gazebo |
| TurtleBot3 simulation world/SDF/URDF | Real robot geometry, frames, sensors, and footprint differ |
| Gazebo `/odom` | Real robot needs wheel odom, visual odom, IMU fusion, or EKF |
| Gazebo `/scan` | Real LiDAR topic/range/frame/noise differ |
| Simulation robot_state_publisher | Need real URDF/xacro and static transforms |
| Simulation emergency stop | Must be replaced by hardware E-stop plus software safety chain |
| `use_sim_time=true` | Real robot must use wall time unless replaying bags |
| fixed `/cmd_vel` connection | Needs mux, limiter, deadman, timeout, and dry-run isolation |

## Minimum Conditions Before Real Robot Dry Run

1. Real robot driver launches without enabling motor power or without connecting Nav2 output to the base.
2. `/scan`, `/odom`, `/tf`, `/tf_static`, and `/cmd_vel` interface contract is documented.
3. `map->odom`, `odom->base_link` or `odom->base_footprint`, and `base->laser` transforms are valid.
4. Real URDF/xacro exists and matches the physical chassis and LiDAR mounting.
5. Real robot parameter profile sets `use_sim_time=false`.
6. Nav2 output is remapped to a non-actuating topic during dry run, for example `/cmd_vel_nav2_dry_run`.
7. Hardware E-stop, operator teleop override, and software velocity timeout are available before active control.

## Minimum Conditions Before Active Control

1. Hardware E-stop button tested with wheels off ground and wheels on ground.
2. `cmd_vel_mux` or `twist_mux` separates teleop, Nav2, and emergency channels.
3. Velocity smoother or limiter clamps linear/angular velocity and acceleration to conservative values.
4. Collision monitor or equivalent near-obstacle stop is active.
5. Base controller has command timeout behavior.
6. Footprint/inflation/costmap ranges match measured robot and LiDAR geometry.
7. Low-speed manual goal succeeds in an empty, controlled area.
8. rosbag2 and run reports capture `/scan`, `/odom`, `/tf`, `/tf_static`, `/cmd_vel*`, `/map`, Nav2 diagnostics, and hardware status.

## Sim Profile Versus Real Profiles

Recommended profiles:

| profile | motion_allowed | use_sim_time | cmd_vel_behavior | purpose |
|---|---:|---:|---|---|
| sim | YES in Gazebo | true | `/cmd_vel` to Gazebo plugin | Current V8.14 workflow |
| real_dry_run | NO | false | Nav2 output remapped away from base | Validate sensors, TF, SLAM, planning |
| real_active | YES, gated | false | Nav2 through mux, limiter, deadman, collision monitor | Low-speed real experiments |

## File Existence Notes

| requested_file | status |
|---|---|
| `scripts/host_run_persistent_interactive_rviz_return_home_v8_14.sh` | FOUND |
| `scripts/host_run_persistent_interactive_rviz_return_home_v8_14_1.sh` | NOT_FOUND |
| `scripts/host_run_visual_planning_explore_v8_14.sh` | FOUND |
| `scripts/host_run_visual_planning_explore_v8_14_1.sh` | NOT_FOUND |
| `scripts/emergency_stop_ground_v8_14.sh` | FOUND |
| `scripts/emergency_stop_ground_v8_14_1.sh` | NOT_FOUND |
| `scripts/monitor_rviz_keepalive_v8_14.sh` | FOUND |
| `scripts/monitor_rviz_keepalive_v8_14_1.sh` | NOT_FOUND |
| `test-log/latest/PERSISTENT_INTERACTIVE_RVIZ_RETURN_HOME_V8_14_FINAL_SUMMARY.md` | FOUND |
| `test-log/latest/RVIZ_KEEPALIVE_SHUTDOWN_FIX_V8_14_1_FINAL_SUMMARY.md` | NOT_FOUND |
