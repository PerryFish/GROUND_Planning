# Single Stable Visual Explore V6 Script Report

Generated: 2026-07-01

V5 failed operationally because its candidate pose loop repeatedly launched and stopped Gazebo, while Ctrl+C did not reliably terminate every child launch process. That allowed Gazebo to keep reopening after the user interrupted the run.

The new emergency stop script is:

/home/nuaa/ZHY/Ground_Explore_v4/scripts/emergency_stop_ground_explore_v4.sh

V5 has been made safer: default multi-candidate search is disabled, MAX_CANDIDATES defaults to 1, child launch PIDs are tracked, and Ctrl+C/TERM call emergency cleanup before writing partial summary/package.

The new preferred path is V6:

/home/nuaa/ZHY/Ground_Explore_v4/scripts/host_run_single_stable_visual_explore_v6.sh

V6 does not search multiple poses by default and does not repeatedly open/close Gazebo. It starts the local official center-spawn launch once with default pose:

robot_x=0.0
robot_y=0.0
robot_z=0.05
robot_yaw=0.0

V6 waits up to 180 seconds, extending to 240 seconds when /odom and odom TF log evidence exists but TF echo is still settling. It treats pose_stability=UNKNOWN as non-blocking only when spawn, /scan, /odom, and odom TF evidence are present. It blocks only on confirmed pose_stability=FAIL with numeric roll/pitch/z evidence.

V6 enters RViz/manual/explore only after runtime spawn evidence, /scan, /odom, selected robot base frame, /map, Nav2 active, NavigateToPose, no costmap out-of-bounds, and non-failing pose stability are confirmed.

Run command:

cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/host_run_single_stable_visual_explore_v6.sh

Emergency stop command if a run misbehaves:

cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/emergency_stop_ground_explore_v4.sh

After a run, inspect:

/home/nuaa/ZHY/Ground_Explore_v4/test-log/latest/SINGLE_STABLE_VISUAL_EXPLORE_V6_FINAL_SUMMARY.md

If the summary is not enough, upload:

/home/nuaa/ZHY/Ground_Explore_v4/latest_single_stable_visual_explore_v6_package.tar.gz
