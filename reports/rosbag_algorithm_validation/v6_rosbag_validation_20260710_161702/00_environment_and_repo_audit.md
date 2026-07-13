# V6-P0-BASELINE-AUDIT

status: PASS_WITH_WARNINGS

## Project

- root: `/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping`
- actual colcon workspace: `/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping/merge_mapping_ws`
- actual src directory: `/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping/merge_mapping_ws/src`
- V6 packages found: `bimodal_map_adapter`, `ground_mapping_bridge`, `ground_3d_projection`, `localization_status_monitor`, `merge_mapping_bringup`, `p3_nav2_action_shadow`, `p4_nav2_shadow_clients`, `p2_synthetic_fast_livo_source`
- FAST-LIVO package in V6: NOT_FOUND
- GNSS_ROS2 package in V6: NOT_FOUND
- current validation did not use `p2_synthetic_fast_livo_source`

## Git

```text
 M reports/U0_host_env_real_home_fix.md
 M reports/V8_14_AUDIT_V8_13_VISUAL_AND_RETURN_HOME.md
?? .git_ground_explore_v4_stable_v8_14/
?? .git_ground_explore_v4_stable_v8_18/
?? GITHUB_UPLOAD_NOTES_STABLE_V8_18.md
?? README_STABLE_V8_18.md
?? RELEASE_NOTES_STABLE_V8_18.md
?? RUN_STABLE_V8_18.md
?? STABLE_V8_18_RELEASE_SUMMARY.md
?? config/jetson_nano_deployment/
?? config/real_robot/
?? jetson_nano_quick_deploy/
?? launch/real_robot/
?? logs/
?? reports/CURRENT_CODE_OPTIMIZATION_SUGGESTIONS_V1.md
?? reports/REAL_ROBOT_DEPLOYMENT_GAP_LIST_V1.md
?? reports/REAL_ROBOT_DEPLOYMENT_READINESS_AUDIT_V1.md
?? reports/REAL_ROBOT_DEPLOYMENT_READINESS_AUDIT_V1_SUMMARY.md
?? reports/REAL_ROBOT_DEPLOYMENT_ROADMAP_V1.md
?? reports/SIM_TO_REAL_RISK_REGISTER_V1.md
?? reports/STABLE_V8_18_LARGE_FILE_GUARD.md
?? reports/STABLE_V8_18_RELEASE_AUDIT.md
?? reports/V8_15_SIM_VALIDATION_METRICS.md
?? reports/V8_15_SIM_VALIDATION_PLAN.md
?? reports/V8_15_SIM_VALIDATION_SUMMARY.md
?? reports/V8_15_SIM_VALIDATION_VISUAL_EVIDENCE.md
?? reports/V8_16_EXECUTION_ENVIRONMENT_DIAGNOSIS.md
?? reports/V8_16_GAZEBO_FAILURE_CLASSIFICATION.md
?? reports/V8_16_HOST_TERMINAL_SIM_VALIDATION_PLAN.md
?? reports/V8_16_SIM_VALIDATION_METRICS.md
?? reports/V8_16_SIM_VALIDATION_SUMMARY.md
?? reports/V8_16_SIM_VALIDATION_VISUAL_EVIDENCE.md
?? reports/V8_17_FORCED_HOST_SIM_VALIDATION_PLAN.md
?? reports/V8_17_HOST_ENVIRONMENT_WARNING_ONLY.md
?? reports/V8_17_SIM_VALIDATION_METRICS.md
?? reports/V8_17_SIM_VALIDATION_SUMMARY.md
?? reports/V8_17_SIM_VALIDATION_VISUAL_EVIDENCE.md
?? reports/V8_18_CTRLC_RVIZ_SHUTDOWN_FIX_AUDIT.md
?? reports/V8_18_CTRLC_RVIZ_SHUTDOWN_FIX_SUMMARY.md
?? reports/V8_18_STOP_RVIZ_KEEPALIVE_REPORT.md
?? reports/V8_19_VIRTUAL_SENSOR_EXPLORATION_COMPLETION_METRICS.md
?? reports/V8_19_VIRTUAL_SENSOR_EXPLORATION_COMPLETION_PLAN.md
?? reports/V8_19_VIRTUAL_SENSOR_EXPLORATION_COMPLETION_SUMMARY.md
?? reports/V8_19_VIRTUAL_SENSOR_MAP_GROWTH_ANALYSIS.md
?? reports/V8_20_BOUNDED_EXPLORATION_PLATEAU_COMPLETION_PLAN.md
?? reports/V8_20_BOUNDED_EXPLORATION_PLATEAU_COMPLETION_PLAN.md.bak_v8_20_overlay_20260709_180107
?? reports/V8_20_BOUNDED_EXPLORATION_PLATEAU_METRICS.md
?? reports/V8_20_BOUNDED_EXPLORATION_PLATEAU_METRICS.md.bak_v8_20_overlay_20260709_180107
?? reports/V8_20_MAP_GROWTH_ANALYSIS.md
?? reports/V8_20_MAP_GROWTH_ANALYSIS.md.bak_v8_20_overlay_20260709_180107
?? reports/V8_20_VIRTUAL_SENSOR_VALIDATION_SUMMARY.md
?? reports/V8_20_VIRTUAL_SENSOR_VALIDATION_SUMMARY.md.bak_v8_20_overlay_20260709_180107
?? reports/V8_21_MAP_GROWTH_ANALYSIS.md
?? reports/V8_21_REPLAN_STORM_MOTION_STALL_EARLY_RECOVERY_PLAN.md
?? reports/V8_21_REPLAN_STORM_MOTION_STALL_METRICS.md
?? reports/V8_21_REPLAN_STORM_RECOVERY_RETURN_HOME_REPORT.md
?? reports/V8_21_VIRTUAL_SENSOR_VALIDATION_SUMMARY.md
?? reports/V8_22_EARLY_REPLAN_STORM_METRICS.md
?? reports/V8_22_GOAL_CHURN_DIAGNOSIS.md
?? reports/V8_22_GOAL_CHURN_SUPPRESSION_EARLY_RECOVERY_PLAN.md
?? reports/V8_22_MAP_GROWTH_ANALYSIS.md
?? reports/V8_22_RECOVERY_RETURN_HOME_REPORT.md
?? reports/V8_22_VIRTUAL_SENSOR_VALIDATION_SUMMARY.md
?? reports/V8_23_MAP_GROWTH_ANALYSIS.md
?? reports/V8_23_RETURN_HOME_RETRY_REPORT.md
?? reports/V8_23_SUMMARY_CORRECTION_MAP_GROWTH_RETURN_HOME_PLAN.md
?? reports/V8_23_VIRTUAL_SENSOR_VALIDATION_SUMMARY.md
?? reports/jetson_nano_deployment/
?? reports/real_robot/
?? ros2_ws/
?? scripts/analyze_v8_19_map_growth.py
?? scripts/audit_real_robot_readiness_v1.sh
?? scripts/audit_v8_18_ctrlc_rviz_shutdown_issue.sh
?? scripts/capture_v8_15_visual_evidence.sh
?? scripts/capture_v8_16_visual_evidence.sh
?? scripts/capture_v8_17_visual_evidence.sh
?? scripts/classify_v8_16_gazebo_failure.py
?? scripts/collect_v8_15_sim_metrics.py
?? scripts/collect_v8_16_sim_metrics.py
?? scripts/collect_v8_17_sim_metrics.py
?? scripts/collect_v8_19_virtual_sensor_metrics.py
?? scripts/collect_v8_20_virtual_sensor_metrics.py
?? scripts/collect_v8_20_virtual_sensor_metrics.py.bak_v8_20_overlay_20260709_180107
?? scripts/collect_v8_21_virtual_sensor_metrics.py
?? scripts/collect_v8_22_virtual_sensor_metrics.py
?? scripts/collect_v8_23_virtual_sensor_metrics.py
?? scripts/diagnose_v8_16_execution_environment.sh
?? scripts/diagnose_v8_17_host_environment_warning_only.sh
?? scripts/diagnose_v8_22_goal_churn.py
?? scripts/emergency_stop_ground_v8_18.sh
?? scripts/export_v8_15_sim_validation_package.sh
?? scripts/export_v8_16_sim_validation_package.sh
?? scripts/export_v8_17_forced_host_sim_validation_package.sh
?? scripts/export_v8_18_ctrlc_rviz_shutdown_fix_package.sh
?? scripts/export_v8_19_virtual_sensor_validation_package.sh
?? scripts/export_v8_20_bounded_exploration_validation_package.sh
?? scripts/export_v8_21_replan_storm_recovery_package.sh
?? scripts/export_v8_22_goal_churn_recovery_package.sh
?? scripts/export_v8_23_summary_correction_package.sh
?? scripts/host_run_v8_15_sim_validation.sh
?? scripts/host_run_v8_16_sim_validation.sh
?? scripts/host_run_v8_17_forced_host_sim_validation.sh
?? scripts/host_run_v8_18_forced_host_sim_validation_shutdown_safe.sh
?? scripts/host_run_v8_19_virtual_sensor_exploration_completion_validation.sh
?? scripts/host_run_v8_20_bounded_exploration_plateau_completion_validation.sh
?? scripts/host_run_v8_20_bounded_exploration_plateau_completion_validation.sh.bak_v8_20_overlay_20260709_180107
?? scripts/host_run_v8_21_replan_storm_motion_stall_early_recovery_validation.sh
?? scripts/host_run_v8_22_goal_churn_suppression_early_recovery_validation.sh
?? scripts/host_run_v8_23_summary_correction_map_growth_return_home_validation.sh
?? scripts/jetson_nano_deployment/
?? scripts/monitor_v8_20_bounded_exploration_plateau.py
?? scripts/monitor_v8_20_bounded_exploration_plateau.py.bak_v8_20_overlay_20260709_180107
?? scripts/monitor_v8_21_replan_storm_motion_stall.py
?? scripts/monitor_v8_22_early_replan_storm.py
?? scripts/real_robot/
?? scripts/recover_v8_21_replan_storm_return_home.py
?? scripts/recover_v8_22_return_home.py
?? scripts/return_home_retry_v8_23.py
?? 
```

## Environment Notes

- Ubuntu/ROS evidence: `00_environment.txt`
- Current shell initially had unrelated overlay `/home/nuaa/ZHY/A_DWA/install`; validation build used an isolated report install base.
- `livox_ros_driver2` package/interface is not installed in the active ROS environment.
- ROS CLI graph introspection is limited by current sandbox socket permissions (`PermissionError: Operation not permitted` and Fast DDS `getifaddrs` errors).

## Evidence

- `00_project_tree.txt`
- `00_environment.txt`
- `00_source_hashes.sha256`
- `evidence/00_v6_src_hashes.sha256`
- `evidence/00_package_candidates.csv`
