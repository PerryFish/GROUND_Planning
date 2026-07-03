# Official Safe Pose TF Visual Explore V7 Script Report

Generated: 2026-07-01

V6 failure point: runtime topics existed, including robot_description, joint_states, scan, odom, map, Nav2 lifecycle, and NavigateToPose. The blocking issue was TF discovery: selected_robot_base_frame=NONE and both odom->base and map->base checks failed.

V7 changes the default spawn pose to robot_x=2.5, robot_y=2.5, robot_z=0.01, robot_yaw=0.0 because earlier evidence showed the map/costmap area was approximately 0.00 to 4.98. This places TurtleBot3 near the center of the usable map instead of at 0.0,0.0 or outside the initial map bounds.

V7 does not run multi-candidate search and does not repeatedly restart Gazebo. It uses the existing local official launch copy:

/home/nuaa/ZHY/Ground_Explore_v4/launch/tb3_simulation_center_spawn_v4.launch.py

RViz is no longer blocked by full core readiness. V7 starts RViz when map and robot_description exist, when scan and odom exist, or when GROUND_EXPLORE_FORCE_RVIZ=1 is set. Manual goal and explore_lite remain gated by TF/Nav2 readiness.

TF discovery is handled by:

/home/nuaa/ZHY/Ground_Explore_v4/scripts/discover_tb3_tf_frames_v7.sh

It samples /tf and /tf_static for 10 seconds, tries tf2_tools view_frames when available, and tests base_footprint, base_link, base_scan, and namespaced TurtleBot3 frames with longer tf2_echo timeouts.

Body static TF repair is handled by:

/home/nuaa/ZHY/Ground_Explore_v4/scripts/repair_robot_body_static_tf_v7.sh

It may restart robot_state_publisher and, if still required, publish only base_footprint->base_link as a temporary body static transform. It never publishes static odom->base and does not fake dynamic odometry TF.

Run command:

cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/host_run_official_safe_pose_tf_visual_explore_v7.sh

After a run, inspect:

/home/nuaa/ZHY/Ground_Explore_v4/test-log/latest/OFFICIAL_SAFE_POSE_TF_VISUAL_EXPLORE_V7_FINAL_SUMMARY.md

If that is not enough, upload:

/home/nuaa/ZHY/Ground_Explore_v4/latest_official_safe_pose_tf_visual_explore_v7_package.tar.gz
