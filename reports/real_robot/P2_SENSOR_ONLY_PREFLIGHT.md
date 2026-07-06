# P2 Sensor-Only Preflight

generated_at=2026-07-05T10:45:48+08:00
root=/home/nuaa/ZHY/Ground_Explore_v4

GROUND_EXPLORE_V4_P2_SENSOR_ONLY_PREFLIGHT
p2_preflight=PASS
ros2_available=YES
ros_domain_id=UNSET
rmw_implementation=UNSET
topic_mapping_exists=YES
frames_config_exists=YES
thresholds_config_exists=YES
p1_topic_mapping_exists=YES
p1_dry_run_profile_exists=YES
use_sim_time_false=YES
active_control_locked=YES
safety_lock_result=FAIL_CLOSED
cmd_vel_publish_allowed=NO
real_cmd_vel_published=NO
ready_for_sensor_only_runtime_check=YES

## Notes

- This preflight does not start Gazebo, RViz, Nav2, SLAM, explore_lite, or any driver.
- This preflight does not publish /cmd_vel or /cmd_vel_nav.
- The P1 safety lock is expected to fail closed unless all active-control confirmations are explicitly set.
