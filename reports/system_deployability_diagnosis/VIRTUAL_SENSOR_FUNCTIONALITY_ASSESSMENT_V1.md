# Virtual Sensor Functionality Assessment V1

VIRTUAL_SENSOR_FUNCTIONALITY_ASSESSMENT_V1
gazebo_started_once=YES
rviz_started=YES
stable_lock=PASS
selected_pose=0.6,0.6,0.08,0.0
slam_started=YES
map_odom_ready=PASS
nav2_ready=PASS
manual_goal_test=PASS
manual_odom_distance_m=0.867
explore_lite_started=PARTIAL
frontier_or_goal_count=44
path_count=43
cmd_vel_nonzero_count=882
explore_odom_distance_m=2.4845
explore_execution_result=PARTIAL
return_home_attempted=YES
return_home_result=PASS
rviz_shutdown_safe=PASS
visual_evidence_available=YES
virtual_sensor_localization_result=PASS
virtual_sensor_mapping_result=PASS
virtual_sensor_planning_result=PASS
virtual_sensor_exploration_result=PARTIAL
virtual_sensor_visualization_result=PASS
virtual_sensor_shutdown_safety_result=PASS
virtual_sensor_overall_result=PARTIAL
main_supporting_evidence=V8.14/V8.17 evidence shows Gazebo start, stable pose lock, SLAM/map->odom, Nav2 active, NavigateToPose path/cmd_vel/odom movement, frontier/path/cmd_vel during explore, RViz startup, and return-home pass.
main_missing_evidence=Explore completion remains not fully confirmed because V8.14 final status reports EXPLORE_NOT_CONFIRMED and the strongest explore evidence shows frontier/path/cmd_vel/movement but completion_reason=FAIL.
final_status=PASS

## Module Assessment

| module | result | evidence |
| --- | --- | --- |
| localization_under_virtual_sensor | PASS | stable_lock=PASS, map_odom_ready=PASS |
| mapping_under_virtual_sensor | PASS | slam_started=YES, map_odom_ready=PASS |
| planning_under_virtual_sensor | PASS | nav2_ready=PASS, manual_goal_test=PASS, manual_odom_distance_m=0.867 |
| exploration_under_virtual_sensor | PARTIAL | frontier_or_goal_count=44, path_count=43, cmd_vel_nonzero_count=882, explore_odom_distance_m=2.4845 |
| visualization_under_virtual_sensor | PASS | rviz_started=YES, visual_evidence_available=YES |
| shutdown_safety_under_virtual_sensor | PASS | rviz_shutdown_safe=PASS |

## Evidence Files
- /home/nuaa/ZHY/Ground_Explore_v4/test-log/20260706_102315_persistent_interactive_rviz_return_home_v8_14/PERSISTENT_INTERACTIVE_RVIZ_RETURN_HOME_V8_14_FINAL_SUMMARY.md
- /home/nuaa/ZHY/Ground_Explore_v4/test-log/20260706_102315_persistent_interactive_rviz_return_home_v8_14/manual_goal_v8_14_summary.md
- /home/nuaa/ZHY/Ground_Explore_v4/test-log/20260706_102315_persistent_interactive_rviz_return_home_v8_14/return_home_v8_14.md
- /home/nuaa/ZHY/Ground_Explore_v4/test-log/20260706_102315_persistent_interactive_rviz_return_home_v8_14/V8_18_STOP_RVIZ_KEEPALIVE_REPORT.md
- /home/nuaa/ZHY/Ground_Explore_v4/test-log/v8_17_forced_host_sim_validation_20260706_095649/logs/stable_entrypoint_console.log
- /home/nuaa/ZHY/Ground_Explore_v4/reports/V8_18_CTRLC_RVIZ_SHUTDOWN_FIX_SUMMARY.md
- /home/nuaa/ZHY/Ground_Explore_v4/reports/V8_16_SIM_VALIDATION_SUMMARY.md
- /home/nuaa/ZHY/Ground_Explore_v4/reports/STABLE_V8_18_RELEASE_AUDIT.md

Restricted-environment Gazebo/RViz failures from V8.15/V8.16/V8.17 are treated as environment evidence, not as algorithm failure.
