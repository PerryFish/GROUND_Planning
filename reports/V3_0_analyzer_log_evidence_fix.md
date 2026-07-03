# V3-0 Analyzer Log Evidence Fix

Generated: 2026-07-01T11:39:55+08:00

run_dir=/home/nuaa/ZHY/Ground_Explore_v4/test-log/20260701_112534_host_full_visual_explore_v2
log_spawn_success=YES
log_odom_advertised=YES
log_odom_tf_published=YES
log_robot_state_publisher_segments=YES
log_nav2_managed_nodes_active=YES
log_costmap_out_of_bounds=YES
log_rviz_crash=YES
spawn_pose_outside_costmap=YES
detected_root=SPAWN_POSE_OUTSIDE_COSTMAP
current_smallest_blocker=Robot spawned outside the initial map/costmap bounds.
recommended_next_fix=FIX_CENTER_SPAWN

The v3 analyzer uses log evidence from official launch logs, ROS logs, and snapshots. If spawn success and odom TF publication are present in logs, it does not classify the run as a complete spawn/odom absence unless both logs and snapshots prove that the topics disappeared permanently.
