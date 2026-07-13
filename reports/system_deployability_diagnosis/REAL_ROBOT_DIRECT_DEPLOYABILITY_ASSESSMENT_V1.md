# Real Robot Direct Deployability Assessment V1

REAL_ROBOT_DIRECT_DEPLOYABILITY_ASSESSMENT_V1
clone_to_robot_board_feasible=CONDITIONAL
compile_on_robot_board_feasible=UNKNOWN
sensor_only_deployable=CONDITIONAL
slam_dry_run_deployable=CONDITIONAL
nav2_dry_run_deployable=CONDITIONAL
active_control_deployable_now=NO
direct_real_robot_deployable_now=NO
main_blockers=missing_verified_real_scan_odom_tf,missing_real_urdf_and_footprint,simulation_entrypoints_use_gazebo_tb3_and_sim_time,missing_verified_cmd_vel_safety_chain,missing_real_nav2_slam_calibration,missing_sensor_only_slam_nav2_dry_run_evidence
minimum_actions_before_real_motion=verify_scan_odom_tf_static,use_sim_time_false,create_real_urdf_and_nav2_slam_profile,add_cmd_vel_mux_deadman_velocity_limiter_collision_monitor,verify_hardware_and_software_estop,run_sensor_only_slam_dry_run_nav2_dry_run,perform_raised_wheel_low_speed_test
final_status=PASS

## Direct Answer

The current code should not be cloned to a real ROS vehicle and launched as active control. Reusable parts exist, but the simulation entrypoints and parameters are not an automatic real robot profile.

Clone and compile are feasible only conditionally: the robot board must have ROS2 Humble, dependencies, workspace build capacity, real sensor/base drivers, and the project-specific launch/profile mapping.

## Assessment Table

| item | status | evidence | required_action |
| --- | --- | --- | --- |
| ROS2 Humble environment | CONDITIONAL | Robot board environment not captured in this diagnosis. | Run readonly environment collection on the board. |
| LiDAR driver | MISSING_OR_UNVERIFIED | No confirmed real /scan evidence in current package. | Install/start driver; verify LaserScan >=5Hz, recommended >=10Hz. |
| camera driver | OPTIONAL_UNVERIFIED | Camera is optional for first 2D LiDAR Nav2 stage. | Validate only if used for perception/depth/recording. |
| odom source | MISSING_OR_UNVERIFIED | Real P2 reports show /odom not validated. | Publish nav_msgs/Odometry >=20Hz with correct frame IDs. |
| TF tree | MISSING_OR_UNVERIFIED | P2 TF report has odom_to_base=FAIL and base_to_laser=FAIL. | Verify odom->base and base->laser. |
| robot_state_publisher / URDF | CONDITIONAL | Simulation TB3 URDF cannot represent the real chassis. | Create real URDF/xacro and static sensor TF. |
| use_sim_time=false | REQUIRED | Simulation configs use sim time; real templates exist but need validation. | Use real profile with use_sim_time=false. |
| Nav2 real params | MISSING_OR_UNVERIFIED | Sim params use TB3-like footprint/speed/costmaps. | Create calibrated real Nav2 params. |
| SLAM real params | CONDITIONAL | Template exists but real scan/frame/range not validated. | Set real scan topic, frame, queue/tolerance/range. |
| robot footprint | MISSING | Physical dimensions not measured in evidence. | Measure footprint or radius and update costmaps. |
| velocity limits | MISSING | Physical limits not calibrated. | Set conservative velocity/acceleration limits. |
| cmd_vel mux | MISSING_OR_UNVERIFIED | Required by previous real robot audits. | Add twist_mux/cmd_vel_mux before motors. |
| deadman | MISSING_OR_UNVERIFIED | No verified operator deadman chain. | Add and test deadman. |
| collision monitor | MISSING_OR_UNVERIFIED | No verified collision monitor. | Add stop/slow zones before active control. |
| hardware estop | MISSING_OR_UNVERIFIED | No independent E-stop evidence. | Install and test hardware E-stop. |
| software estop | MISSING_OR_UNVERIFIED | Sim emergency stop is not sufficient for real motion. | Add tested software stop in command chain. |
| log/evidence package | CONDITIONAL | Existing evidence packages are sim/static. | Record real sensor-only and dry-run packages. |
| performance on compute board | UNKNOWN | Compute board runtime data not collected. | Collect CPU/RAM/load during sensor-only and SLAM dry-run. |
| network / DDS if remote | UNKNOWN | Remote DDS/network not validated. | Fix ROS_DOMAIN_ID/RMW/multicast settings. |
| camera optional role | OPTIONAL | 2D first deployment can use LiDAR only. | Treat camera as recording/perception until validated. |

## Deployment Modes

| mode | deployability | reason |
| --- | --- | --- |
| clone code | CONDITIONAL | Source can be copied, but board dependencies and writable workspace are not proven. |
| compile | UNKNOWN | No build log from the target board exists. |
| interface auto-adapt | NO | Real `/scan`, `/odom`, `/tf`, URDF, footprint, and safety chain are robot-specific. |
| direct active control | NO | Missing verified command safety chain and real params. |
| readonly deployment | CONDITIONAL | Safe after confirming no `/cmd_vel` publication and only collecting graph/sensor evidence. |
| SLAM dry-run | CONDITIONAL | Requires valid real `/scan`, `/odom`, `/tf`, `/tf_static`, use_sim_time=false. |
| Nav2 dry-run | CONDITIONAL | Requires SLAM/map/TF and Nav2 output remapped away from motors. |
| low-speed motion test | CONDITIONAL | Only after safety chain, E-stop, raised-wheel test, and conservative limits. |
