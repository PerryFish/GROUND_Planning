# Ground Explore V4 Visual TF RMW Fix Report

Generated: 2026-06-30T12:20:38+08:00

## 1. Current Problem

Gazebo and RViz can open from the host terminal, but planning/explore does not proceed and RViz cannot show the robot. The recovered logs show FastDDS SHM lock failures, `gzserver` death, unstable `spawn_entity`, disconnected TF between `odom` and `base_link`, Nav2 lifecycle transition errors, and A_DWA path pollution in the ROS/Gazebo environment.

## 2. W0 Audit

fastdds_shm_error_before=YES
gzserver_exit_255_before=YES
spawn_entity_unstable=YES
nav2_lifecycle_transition_error=YES
tf_odom_base_disconnected=YES
rviz_robotmodel_invisible_likely=YES
gazebo_model_path_polluted_before=YES
a_dwa_ament_pollution_before=YES

Root cause before this round: polluted A_DWA underlay/model paths plus FastDDS SHM lock failures destabilized Gazebo spawn, TF, Nav2 lifecycle, and RViz RobotModel.

## 3. W1 Clean Visual Environment

Created:

- `scripts/env_ground_explore_clean_visual.sh`
- `config/fastdds_udp_only.xml`

The clean env script unsets inherited `AMENT_PREFIX_PATH`, `CMAKE_PREFIX_PATH`, `COLCON_PREFIX_PATH`, `GAZEBO_MODEL_PATH`, `GAZEBO_PLUGIN_PATH`, and `GAZEBO_RESOURCE_PATH`, sources `/opt/ros/humble/setup.bash`, then sources `ros2_ws/install/local_setup.bash` instead of the polluted `ros2_ws/install/setup.bash`. It filters any remaining `/home/nuaa/ZHY/A_DWA` entries.

Validation result:

clean_env_created=PASS
a_dwa_removed_from_env=PASS
clean_gazebo_model_path=PASS
selected_visual_rmw=FAST_DDS_UDP_ONLY

## 4. W2 RMW Transport Probe

fastdds_udp_only_shm_error=NO
fastdds_udp_only_gzserver=FAIL
cyclone_available=FAIL
cyclone_shm_error=NO
cyclone_gzserver=FAIL
selected_visual_rmw=FAST_DDS_UDP_ONLY

FastDDS UDP-only removed the previous `RTPS_TRANSPORT_SHM open_and_lock_file failed` errors. CycloneDDS was not installed in the detected ROS environment, so no automatic switch was performed.

## 5. W3 Gazebo GUI + Nav2 + SLAM Clean Startup

Executed:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4
bash scripts/run_tb3_nav2_slam_visual_clean.sh
```

Result:

fastdds_shm_error_after=NO
gzserver_exit_255_after=NO
gzserver_alive=FAIL
gzclient_alive=FAIL
gazebo_node=FAIL
turtlebot_spawned=FAIL
robot_state_publisher=FAIL
robot_description_topic=FAIL
joint_states_topic=FAIL
scan_topic=FAIL
odom_topic=FAIL
tf_map_odom=FAIL
tf_odom_base_footprint=FAIL
tf_base_footprint_base_link=FAIL
tf_map_base=FAIL
nav2_lifecycle_active=FAIL
navigate_to_pose_action=FAIL
visual_core_ready=FAIL

New blocking log:

```text
getifaddrs: Operation not permitted
TRANSPORT_UDP Error: Error creating socket: Operation not permitted
RTPS_PARTICIPANT Error: User transport failed to register
Caught exception in launch: Not enough memory in the buffer stream
```

This means the SHM issue was bypassed, but the current shell cannot create the UDP transport required by the FastDDS UDP-only profile. In the host GUI terminal this may not reproduce, so the next command should be run from the host terminal, not from a restricted execution shell.

## 6. W4 RViz RobotModel Check

Created:

- `scripts/run_rviz_visual_clean.sh`
- `rviz/ground_explore_v4_visual.rviz`

Not executed because W3 visual core failed. RViz RobotModel visibility requires `/robot_description`, `/joint_states`, and connected `map -> odom -> base` TF.

## 7. W5 Manual Goal Visual Test

Created:

- `scripts/run_manual_goal_visual_test.sh`

Not executed because W3 visual core failed. The script generates a goal from current `map -> base_footprint` or `map -> base_link` pose at 0.6 m forward, with 0.4 m and 0.25 m fallback distances.

## 8. W6 explore_lite Visual Test

Created:

- `scripts/run_m_explore_visual_clean.sh`

Not executed because manual goal was not run. The script uses `config/explore_lite_ground_v4.yaml` when available and samples frontier, goal, cmd_vel, and odom movement for 120 seconds.

## 9. Files Added Or Modified

Added:

- `config/fastdds_udp_only.xml`
- `config/selected_visual_rmw.env`
- `scripts/env_ground_explore_clean_visual.sh`
- `scripts/probe_rmw_visual_transport.sh`
- `scripts/run_tb3_nav2_slam_visual_clean.sh`
- `scripts/run_rviz_visual_clean.sh`
- `scripts/run_manual_goal_visual_test.sh`
- `scripts/run_m_explore_visual_clean.sh`
- `scripts/print_visual_clean_commands.sh`
- `rviz/ground_explore_v4_visual.rviz`
- `reports/W0_visual_failure_env_pollution_audit.md`
- `reports/W1_clean_visual_env_created.md`
- `reports/W2_rmw_transport_probe.md`
- `reports/W3_visual_clean_core_startup.md`
- `reports/W4_rviz_robotmodel_visual_check.md`
- `reports/W5_manual_goal_visual_test.md`
- `reports/W6_m_explore_visual_clean.md`
- `reports/W7_visual_clean_commands.md`

Modified:

- `scripts/export_ground_debug_package.sh` now includes `rviz`.

No m-explore source was modified. No system Nav2, SLAM Toolbox, or `/opt/ros/humble` source was modified.

## 10. PASS/PARTIAL/FAIL Table

clean_env_created=PASS
a_dwa_removed_from_env=PASS
fastdds_shm_error_after=NO
selected_visual_rmw=FAST_DDS_UDP_ONLY
visual_core_ready=FAIL
rviz_robotmodel_visible_likely=NOT_RUN
manual_goal_visual_result=NOT_RUN
explore_visual_clean=NOT_RUN

## 11. Current Minimal Unclosed Link

The current smallest unclosed link is clean visual core startup: FastDDS SHM lock errors are gone, but the current execution shell fails to create UDP transport sockets, so Gazebo/Nav2/SLAM never reach a valid ROS graph. Run the clean visual startup from the host Ubuntu GUI terminal where Gazebo/RViz normally open.

## 12. Next Step

Run the clean startup in Terminal 1 on the host GUI session:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4
bash scripts/run_tb3_nav2_slam_visual_clean.sh
```

If `visual_core_ready=PASS` or it is `PARTIAL` with `gzserver_alive=PASS`, `turtlebot_spawned=PASS`, `tf_map_base=PASS`, `nav2_lifecycle_active=PASS`, and `navigate_to_pose_action=PASS`, then start RViz:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4
bash scripts/run_rviz_visual_clean.sh
```

Then run manual goal:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4
bash scripts/run_manual_goal_visual_test.sh
```

Only after manual goal passes, run explore_lite:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4
bash scripts/run_m_explore_visual_clean.sh
```
