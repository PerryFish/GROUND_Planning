# System Deployability Diagnosis Plan V1

SYSTEM_DEPLOYABILITY_DIAGNOSIS_PLAN_V1
ground_root=/home/nuaa/ZHY/Ground_Explore_v4
merge_root=/home/nuaa/ZHY/Ground_Explore_v4_merge_Mapping
algorithm_modified=NO
gazebo_runtime_test_performed=NO
rviz_runtime_test_performed=NO
real_robot_connected=NO
real_cmd_vel_published=NO

## Scope

This stage reads existing reports, logs, launch files, and configs only. It does not modify localization, mapping, planning, explore_lite, Nav2, or FAST-LIVO core logic.

## Steps

1. Index existing V8.14-V8.18 simulation evidence.
2. Assess virtual sensor localization, mapping, planning, exploration, visualization, and shutdown safety.
3. Assess whether the code can be directly deployed on a real ROS2 robot.
4. List required real robot ROS topics, frames, profiles, safety gates, and validation stages.
5. Re-state the merge mapping P5 blocker and required FAST-LIVO inputs.
6. Export a diagnosis package without bag/db3/mcap files.
